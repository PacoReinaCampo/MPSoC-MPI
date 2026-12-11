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

with Ada.Text_IO;
with Interfaces; use Interfaces;
with Peripheral_Design; use Peripheral_Design;

procedure Peripheral_Test is
   use type Word;

   Base : constant Word := 16#180#;
   Device : Model;
   Reply : Bus_Output;
   Pins : Core_Input;
   Peer : Core_Output;
   use type Interfaces.Unsigned_64;
   Cycles : Natural := 0;

   procedure Require (Condition : Boolean; Message : String) is
   begin
      if not Condition then
         raise Program_Error with Message;
      end if;
   end Require;

   --  A finite cycle budget makes deadlocked handshakes fail the test.
   procedure Step (Signals : Bus_Input) is
   begin
      Cycles := Cycles + 1;
      Require (Cycles <= 4096, "cycle budget exceeded");
      Tick (Device, Signals, Pins, Reply, Peer);
   end Step;

   procedure Reset_Bus is
   begin
      Step ((Puc_Rst => True, others => <>));
   end Reset_Bus;

   --  Drive a complete transaction through this protocol's public tick API.
   procedure Exchange
     (Offset : Word; Writing : Boolean; Data, Strobe : Word; Result : out Word)
   is
      Address : constant Word := Base + Offset;
      Signals : Bus_Input;
   begin

      Signals.Per_En := True;
      Signals.Per_Addr := Address / 2;
      Result := 0;
      for Half in 0 .. 1 loop
         Signals.Per_We := (if Writing then Shift_Right (Strobe, 2 * Half) and 3 else 0);
         Signals.Per_Din := Shift_Right (Data, 16 * Half) and 16#FFFF#;
         if not Writing or Signals.Per_We /= 0 then
            Step (Signals);
            Require (not Reply.Access_Fault, "BackBone access response");
            Result := Result or Shift_Left (Reply.Per_Dout, 16 * Half);
         end if;
         Signals.Per_Addr := Signals.Per_Addr + 1;
      end loop;
   end Exchange;

   procedure Write_Word (Offset, Data : Word; Strobe : Word := 15) is
      Ignored : Word;
   begin
      Exchange (Offset, True, Data, Strobe, Ignored);
   end Write_Word;

   procedure Verify_Read (Offset, Expected : Word) is
      Data : Word;
   begin
      Exchange (Offset, False, 0, 15, Data);
      Require (Data = Expected, "unexpected value at offset" & Word'Image (Offset) &
        ": expected" & Word'Image (Expected) & ", observed" & Word'Image (Data));
   end Verify_Read;

begin
   Initialize (Device, (Base_Address => Base, others => <>));
   Reset_Bus;

   Verify_Read (0, 1);
   Write_Word (Endpoint_Stride + Reg_Data, 2);
   Write_Word (Endpoint_Stride + Reg_Data, 16#1234_5678#);
   Step ((others => <>));
   Require (not Peer.Outgoing_Valid (1), "partial packet must stay private");
   Write_Word (Endpoint_Stride + Reg_Data, 16#8765_4321#);
   Step ((others => <>));
   Require (Peer.Outgoing_Valid (1) and not Peer.Outgoing_Last (1) and
              Peer.Outgoing_Flit (1) = 16#1234_5678#, "first packet flit");
   Pins.Outgoing_Ready (1) := True;
   Step ((others => <>));
   Step ((others => <>));
   Require (Peer.Outgoing_Valid (1) and Peer.Outgoing_Last (1) and
              Peer.Outgoing_Flit (1) = 16#8765_4321#, "last packet flit");

   Pins.Incoming_Valid (1) := True;
   Pins.Incoming_Last (1) := True;
   Pins.Incoming_Flit (1) := 16#ACE0_1234#;
   Step ((others => <>));
   Require (Peer.Incoming_Ready (1), "network receive handshake");
   Pins.Incoming_Valid (1) := False;
   Verify_Read (Endpoint_Stride + Reg_Data, 1);
   Verify_Read (Endpoint_Stride + Reg_Data, 16#ACE0_1234#);
   Verify_Read (Endpoint_Stride + Reg_Status, 0);
   Require (not Peer.IRQ, "drained receive queue");
   Ada.Text_IO.Put_Line ("MPI BB tests passed");
end Peripheral_Test;
