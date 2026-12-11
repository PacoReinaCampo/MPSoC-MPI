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

   procedure Reset_Core (Device : in out Model) is
   begin
      Device.Core := (others => <>);
   end Reset_Core;

   procedure Initialize (Device : in out Model; Config : Configuration := (others => <>))
   is
      Window : constant Wide := Wide (Config.Endpoints) * Wide (Endpoint_Stride) + 8;
   begin
      if Config.Base_Address mod 4 /= 0 or Wide (Config.Base_Address) + Window > 32768 then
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
     (Device : in out Model; Address, Lanes : Word; Commit : Boolean := True) return Word
   is
      Offset : constant Word := Decode (Device, Address);
   begin
      if Lanes = 0 then
         return 0;
      end if;
      return Read_Register (Device, Offset, Lanes, Commit) and Byte_Mask (Lanes);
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
      Address : Word;
      Value, Offset : Word;
      Half : Natural;
   begin
      Reply := (others => <>);
      --  Commit a 32-bit packet access once per ordered pair of halfwords.
      if Signals.Per_En then
         begin
            if Signals.Per_Addr > 16#3FFF# then
               raise Decode_Error;
            elsif Signals.Per_We > 3 or Signals.Per_Din > 16#FFFF# then
               raise Access_Error;
            end if;
            Address := Shift_Left (Signals.Per_Addr, 1);
            Offset := Decode (Device, Address);
            Half := Natural (Address and 2);
            if Offset = 0 or Offset mod Endpoint_Stride = Reg_Status then
               if Signals.Per_We = 0 then
                  Value := Access_Read (Device, Address, Shift_Left (3, Half));
                  Reply.Per_Dout := Shift_Right (Value, 8 * Half);
               else
                  Access_Write (Device, Port_State, Address,
                    Shift_Left (Signals.Per_Din, 8 * Half), Shift_Left (Signals.Per_We, Half));
               end if;
            elsif Signals.Per_We = 0 then
               if Half = 0 then
                  Value := Access_Read (Device, Address, 15);
                  Reply.Per_Dout := Value and 16#FFFF#;
                  Port_State.Snapshot_High := Shift_Right (Value, 16);
                  Port_State.Snapshot_Address := Offset;
                  Port_State.Snapshot_Valid := True;
               elsif Port_State.Snapshot_Valid and Port_State.Snapshot_Address = Offset then
                  Reply.Per_Dout := Port_State.Snapshot_High;
                  Port_State.Snapshot_Valid := False;
               else
                  raise Access_Error;
               end if;
            elsif Signals.Per_We /= 3 then
               Port_State.Write_Staged := False;
               raise Access_Error;
            elsif Half = 0 then
               Port_State.Write_Staged := True;
               Port_State.Staged_Offset := Offset;
               Port_State.Staged_Low := Signals.Per_Din;
            else
               if not Port_State.Write_Staged or Port_State.Staged_Offset /= Offset then
                  Port_State.Write_Staged := False;
                  raise Access_Error;
               end if;
               Port_State.Write_Staged := False;
               Access_Write (Device, Port_State, Address,
                 Shift_Left (Signals.Per_Din, 16) or Port_State.Staged_Low, 15);
            end if;
         exception
            when Decode_Error | Access_Error =>
               Reply.Access_Fault := True;
         end;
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
      if Signals.Puc_Rst then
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
