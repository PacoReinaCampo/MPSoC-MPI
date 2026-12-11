-- Copyright (c) 2020-2024 by the author(s)                                      --
--                                                                               --
-- Permission is hereby granted, free of charge, to any person obtaining a copy  --
-- of this software and associated documentation files (the "Software"), to deal --
-- in the Software without restriction, including without limitation the rights  --
-- to use, copy, modify, merge, publish, distribute, sublicense, and/or sell     --
-- copies of the Software, and to permit persons to whom the Software is         --
-- furnished to do so, subject to the following conditions:                      --
--                                                                               --
-- The above copyright notice and this permission notice shall be included in    --
-- all copies or substantial portions of the Software.                           --
--                                                                               --
-- THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR    --
-- IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,      --
-- FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE   --
-- AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER        --
-- LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, --
-- OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN     --
-- THE SOFTWARE.                                                                 --
--                                                                               --
-- ============================================================================= --
-- Author(s):                                                                    --
--   Paco Reina Campo <pacoreinacampo@queenfield.tech>                           --
--                                                                               --

with Interfaces; use Interfaces;

package body Peripheral_Design is
   subtype Wide is Unsigned_64;

   --  Translate a byte address to its aligned register or RAM word offset.
   function Decode (Device : Model; Address : Word) return Word is
      Offset : Word;
   begin
      if Address < Device.Config.Base_Address or else
        Wide (Address - Device.Config.Base_Address) >= Device.Window
      then
         raise Decode_Error;
      end if;
      Offset := (Address - Device.Config.Base_Address) and not 3;

      if Offset /= 0 and then
        (Offset < Endpoint_Stride or else Offset mod Endpoint_Stride not in Reg_Data | Reg_Status)
      then
         raise Decode_Error;
      end if;
      return Offset;
   end Decode;

   --  Compute the lane enables for naturally aligned byte, halfword, or word access.
   function Transfer_Lanes (Address : Word; Size : Natural) return Word is
   begin
      if Size > 2 or else Address mod (2 ** Size) /= 0 then
         raise Access_Error;
      end if;
      return Shift_Left (2 ** (2 ** Size) - 1, Natural (Address and 3));
   end Transfer_Lanes;

   function Byte_Mask (Lanes : Word) return Word is
      Mask : Word := 0;
   begin
      if Lanes > 15 then
         raise Access_Error;
      end if;
      for Lane in 0 .. 3 loop
         if (Lanes and Shift_Left (1, Lane)) /= 0 then
            Mask := Mask or Shift_Left (255, 8 * Lane);
         end if;
      end loop;
      return Mask;
   end Byte_Mask;

   function Bit (Enabled : Boolean; Position : Natural := 0) return Word is
     (Shift_Left (Word (Boolean'Pos (Enabled)), Position));

   --  Use wider arithmetic to detect overflow before truncating an address.
   function Beat_Address (Burst : Burst_State; Index : Natural) return Wide is
      Step : constant Wide := 2 ** Burst.Size;
      Span : constant Wide := Wide (Burst.Count) * Step;
      First : constant Wide := Wide (Burst.Start);
      Boundary : constant Wide := First / Span * Span;
   begin
      case Burst.Kind is
         when 0 =>
            return First;
         when 2 =>
            return Boundary + (First - Boundary + Wide (Index) * Step) mod Span;
         when others =>
            return First + Wide (Index) * Step;
      end case;
   end Beat_Address;

   --  Reject invalid sizes, burst encodings, and 4 KiB crossings.
   function Start_Burst
     (Address : Word; Length, Size, Kind, Id, Id_Width : Natural;
      Locked : Boolean) return Burst_State
   is
      Result : Burst_State :=
        (Active => True, Start => Address, Count => Natural'Min (Length, 255) + 1,
         Size => Size, Kind => Kind, Id => Id, Response => 2, others => <>);
      Last : Wide;
   begin
      if Length > 255 or else Size > 2 or else Kind > 2 or else Locked
        or else Id >= 2 ** Id_Width
        or else Address mod (2 ** Size) /= 0
        or else (Kind = 0 and Result.Count > 16)
        or else (Kind = 2 and Result.Count not in 2 | 4 | 8 | 16)
      then
         return Result;
      end if;

      for Index in 0 .. Result.Count - 1 loop
         Last := Beat_Address (Result, Index) + (2 ** Size) - 1;
         if Last / 4096 /= Wide (Address) / 4096 then
            return Result;
         end if;
      end loop;
      Result.Valid := True;
      Result.Response := 0;
      return Result;
   end Start_Burst;

   procedure Reset_Core (Device : in out Model) is
   begin
      Device.Core := (others => <>);
   end Reset_Core;

   procedure Initialize (Device : in out Model; Config : Configuration := (others => <>))
   is
      Window : constant Wide := Wide (Config.Endpoints) * Wide (Endpoint_Stride) + 8;
   begin
      if Config.Base_Address mod 4 /= 0 or Wide (Config.Base_Address) + Window > 2 ** 32 then
         raise Constraint_Error with "invalid peripheral address window";
      end if;

      Device := (Config => Config, Window => Window, others => <>);
      Device.Port := (others => <>);
      Reset_Core (Device);
   end Initialize;

   function Read_Register
     (Device : in out Model; Offset, Lanes : Word; Commit : Boolean) return Word
   is

      Index : constant Natural := Natural (Offset / Endpoint_Stride);
      Item : Flit;
   begin
      if Index = 0 then
         return Word (Device.Config.Endpoints);
      end if;
      declare
         Port : Endpoint renames Device.Core.Ports (Index);
      begin
         if Offset mod Endpoint_Stride = Reg_Status then
            return Bit (not Port.RX.Is_Empty) or
              Bit (not Port.TX.Is_Empty or Port.Control_Valid, 1);
         elsif Lanes /= 15 then
            raise Access_Error;
         elsif Port.RX_Remaining /= 0 then
            Item := Port.RX.First_Element;
            if Commit then
               Port.RX.Delete_First;
               Port.RX_Remaining := Port.RX_Remaining - 1;
            end if;
            return Word (Item.Data and 16#FFFF_FFFF#);
         end if;

         --  Report packet length before exposing its payload words.
         for Position in Port.RX.First_Index .. Port.RX.Last_Index loop
            if Port.RX.Element (Position).Last then
               if Commit then
                  Port.RX_Remaining := Position;
               end if;
               return Word (Position);
            end if;
         end loop;
         return 0;
      end;
   end Read_Register;

   procedure Write_Register (Device : in out Model; Offset, Data, Mask : Word) is

      Index : constant Natural := Natural (Offset / Endpoint_Stride);
   begin
      if Index = 0 then
         raise Access_Error;
      end if;
      declare
         Port : Endpoint renames Device.Core.Ports (Index);
      begin
         if Offset mod Endpoint_Stride = Reg_Status then
            if (Mask and 255) /= 0 then
               Port.Enabled := True;
            end if;
         elsif Mask /= Word'Last then
            raise Access_Error;
         elsif Port.TX_Left = 0 then
            if Data = 0 or Data > Word (Device.Config.Depth - Natural (Port.TX.Length)) then
               raise Access_Error;
            end if;
            --  Reserve capacity for the whole packet before accepting any data.
            Port.TX_Left := Natural (Data);
         else
            Port.TX_Left := Port.TX_Left - 1;
            Port.TX_Stage.Append (New_Item => Flit'(Wide (Data), Port.TX_Left = 0));
            if Port.TX_Left = 0 then
               Port.TX.Append (Port.TX_Stage);
               Port.TX_Stage.Clear;
            end if;
         end if;
      end;
   end Write_Register;

   function Access_Read
     (Device : in out Model; Address, Lanes : Word) return Word
   is
      Offset : constant Word := Decode (Device, Address);
   begin
      if Lanes = 0 then
         return 0;
      end if;
      return Read_Register (Device, Offset, Lanes, True) and Byte_Mask (Lanes);
   end Access_Read;

   procedure Access_Write
     (Device : in out Model; Port_State : in out Peripheral_Design.Port_State;
      Address, Data, Lanes : Word)
   is
      pragma Unreferenced (Port_State);
      Offset : constant Word := Decode (Device, Address);
      Mask : constant Word := Byte_Mask (Lanes);
   begin
      if Mask /= 0 then
         Write_Register (Device, Offset, Data, Mask);
      end if;
   end Access_Write;

   procedure Tick_Bus
     (Device : in out Model; Port_State : in out Peripheral_Design.Port_State;
      Signals : Bus_Input; Reply : out Bus_Output)
   is
      Address, Lanes : Word;
      Expected_Last : Boolean;
   begin
      --  Ready is sampled before any buffers are consumed or filled.
      Reply := Port_State.Response;
      if not Reply.Bvalid then
         Reply.Bid := 0;
         Reply.Bresp := 0;
      end if;
      if not Reply.Rvalid then
         Reply.Rid := 0;
         Reply.Rresp := 0;
         Reply.Rdata := 0;
         Reply.Rlast := False;
      end if;
      Reply.Awready := not (Port_State.AW.Active or Reply.Bvalid);
      Reply.Wready := not (Port_State.W_Full or Reply.Bvalid);
      Reply.Arready := not (Port_State.AR.Active or Reply.Rvalid);

      if Reply.Bvalid and Signals.Bready then
         Port_State.Response.Bvalid := False;
      end if;
      if Reply.Rvalid and Signals.Rready then
         Port_State.Response.Rvalid := False;
         if Reply.Rlast then
            Port_State.AR.Active := False;
         end if;
      end if;

      if Reply.Awready and Signals.Awvalid then
         Port_State.AW := Start_Burst
           (Signals.Awaddr, Signals.Awlen, Signals.Awsize, Signals.Awburst,
            Signals.Awid, Device.Config.Id_Width, Signals.Awlock);
      end if;
      if Reply.Wready and Signals.Wvalid then
         Port_State.W_Full := True;
         Port_State.Wdata := Signals.Wdata;
         Port_State.Wstrb := Signals.Wstrb;
         Port_State.Wlast := Signals.Wlast;
      end if;
      if Reply.Arready and Signals.Arvalid then
         Port_State.AR := Start_Burst
           (Signals.Araddr, Signals.Arlen, Signals.Arsize, Signals.Arburst,
            Signals.Arid, Device.Config.Id_Width, Signals.Arlock);
      end if;

      --  A W beat can arrive before AW. Retire it only once its address is known.
      if Port_State.AW.Active and Port_State.W_Full then
         Expected_Last := Port_State.AW.Index + 1 = Port_State.AW.Count;
         if Port_State.Wlast /= Expected_Last then
            Port_State.AW.Response := Natural'Max (2, Port_State.AW.Response);
         elsif Port_State.AW.Valid then
            begin
               Address := Word (Beat_Address (Port_State.AW, Port_State.AW.Index));
               Lanes := Transfer_Lanes (Address, Port_State.AW.Size);
               if (Port_State.Wstrb and not Lanes) /= 0 then
                  raise Access_Error;
               end if;
               Access_Write (Device, Port_State, Address,
                             Port_State.Wdata, Port_State.Wstrb);
            exception
               when Decode_Error =>
                  Port_State.AW.Response := 3;
               when Access_Error =>
                  Port_State.AW.Response := Natural'Max (2, Port_State.AW.Response);
            end;
         end if;
         Port_State.W_Full := False;
         Port_State.AW.Index := Port_State.AW.Index + 1;
         if Expected_Last or Port_State.Wlast then
            Port_State.Response.Bvalid := True;
            Port_State.Response.Bid := Port_State.AW.Id;
            Port_State.Response.Bresp := Port_State.AW.Response;
            Port_State.AW.Active := False;
         end if;
      elsif Port_State.AR.Active and not Port_State.Response.Rvalid then
         Port_State.Response.Rdata := 0;
         Port_State.Response.Rresp := Port_State.AR.Response;
         if Port_State.AR.Valid then
            begin
               Address := Word (Beat_Address (Port_State.AR, Port_State.AR.Index));
               Lanes := Transfer_Lanes (Address, Port_State.AR.Size);
               Port_State.Response.Rdata := Access_Read (Device, Address, Lanes);
            exception
               when Decode_Error =>
                  Port_State.Response.Rresp := 3;
               when Access_Error =>
                  Port_State.Response.Rresp := 2;
            end;
         end if;
         Port_State.AR.Index := Port_State.AR.Index + 1;
         Port_State.Response.Rlast := Port_State.AR.Index = Port_State.AR.Count;
         Port_State.Response.Rvalid := True;
         Port_State.Response.Rid := Port_State.AR.Id;
      end if;
   end Tick_Bus;

   procedure Advance_Core (Device : in out Model; Inputs : Core_Input; Outputs : Core_Output) is

      Incoming, Keep, Source, Destination : Wide;

   begin
      for Index in 1 .. Device.Config.Endpoints loop
         declare
            Port : Endpoint renames Device.Core.Ports (Index);
            Last : constant Boolean := Inputs.Incoming_Last (Index);
         begin
            if Outputs.Outgoing_Valid (Index) then
               if Port.Selected_Control then
                  if Inputs.Outgoing_Ready (Index) then
                     Port.Control_Valid := False;
                  end if;
               else
                  --  Discovery replies cannot interrupt stalled or partially sent packets.
                  Port.Data_Locked :=
                    not (Inputs.Outgoing_Ready (Index) and Outputs.Outgoing_Last (Index));
                  if Inputs.Outgoing_Ready (Index) then
                     Port.TX.Delete_First;
                  end if;
               end if;
            end if;
            if Inputs.Incoming_Valid (Index) and Outputs.Incoming_Ready (Index) then
               Incoming := Inputs.Incoming_Flit (Index);
               if Port.Selected_Query then
                  Source := Shift_Right (Incoming, 19) and 31;
                  Destination := Shift_Right (Incoming, 27) and 31;
                  Keep := Incoming and not (Shift_Left (Wide'(31), 19) or
                    Shift_Left (Wide'(31), 27) or 3);
                  Port.Control := Keep or Shift_Left (Source, 27) or
                    Shift_Left (Destination, 19) or Wide (Bit (Port.Enabled_Before_Access, 1)) or 1;
                  Port.Control_Valid := True;
               elsif Port.Discard then
                  Port.Discard := not Last;
               elsif Natural (Port.RX_Stage.Length) = Device.Config.Depth - 1 and not Last then
                  --  Drop an oversized packet through its LAST marker.
                  Port.RX_Stage.Clear;
                  Port.Discard := True;
               else
                  Port.RX_Stage.Append (New_Item => Flit'(Incoming, Last));
                  if Last then
                     Port.RX.Append (Port.RX_Stage);
                     Port.RX_Stage.Clear;
                  end if;
               end if;
            end if;
         end;
      end loop;
   end Advance_Core;
   procedure Tick
     (Device  : in out Model;
      Signals : Bus_Input;
      Inputs  : Core_Input;
      Reply   : out Bus_Output;
      Outputs : out Core_Output)
   is
      Port_Copy : Port_State := Device.Port;
   begin
      Outputs := (others => <>);
      if not Signals.Aresetn then
         Device.Port := (others => <>);
         Reset_Core (Device);
         Reply := (others => <>);

         return;
      end if;

      for Index in 1 .. Device.Config.Endpoints loop
         if Shift_Right (Inputs.Incoming_Flit (Index), Device.Config.Flit_Width) /= 0 then
            raise Constraint_Error with "network flit exceeds configured width";
         end if;
      end loop;

      --  Capture the selected flit and its source before any bus access.
      for Index in 1 .. Device.Config.Endpoints loop
         declare
            Port : Endpoint renames Device.Core.Ports (Index);
            Incoming : constant Wide := Inputs.Incoming_Flit (Index);
         begin
            Port.Selected_Query := Inputs.Incoming_Valid (Index) and
              Inputs.Incoming_Last (Index) and Port.RX_Stage.Is_Empty and
              not Port.Discard and (Shift_Right (Incoming, 24) and 7) = 7 and
              (Incoming and 1) = 0;
            Port.Selected_Control := Port.Control_Valid and not Port.Data_Locked;
            Port.Enabled_Before_Access := Port.Enabled;

            Outputs.Incoming_Ready (Index) :=
              (if Port.Selected_Query then not Port.Control_Valid else Port.Discard or
               Natural (Port.RX.Length) + Natural (Port.RX_Stage.Length) < Device.Config.Depth);
            Outputs.Outgoing_Valid (Index) := Port.Selected_Control or not Port.TX.Is_Empty;
            if Port.Selected_Control then
               Outputs.Outgoing_Last (Index) := True;
               Outputs.Outgoing_Flit (Index) := Port.Control;
            elsif not Port.TX.Is_Empty then
               Outputs.Outgoing_Last (Index) := Port.TX.First_Element.Last;
               Outputs.Outgoing_Flit (Index) := Port.TX.First_Element.Data;
            end if;
            Outputs.IRQ := Outputs.IRQ or not Port.RX.Is_Empty;
         end;
      end loop;
      Tick_Bus (Device, Port_Copy, Signals, Reply);
      Device.Port := Port_Copy;
      Advance_Core (Device, Inputs, Outputs);
   end Tick;

end Peripheral_Design;
