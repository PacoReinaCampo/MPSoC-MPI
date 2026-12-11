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

with Interfaces;
with Ada.Containers.Vectors;

package Peripheral_Design is
   subtype Word is Interfaces.Unsigned_32;
   use type Word;

   subtype Network_Word is Interfaces.Unsigned_64;
   subtype Endpoint_Index is Positive range 1 .. 127;
   type Network_Flags is array (Endpoint_Index) of Boolean;
   type Network_Flits is array (Endpoint_Index) of Network_Word;
   Endpoint_Stride : constant Word := 16#2000#;
   Reg_Data : constant Word := 0;
   Reg_Status : constant Word := 4;

   Decode_Error : exception;
   Access_Error : exception;

   type Configuration is record
      Base_Address : Word := 0;
      Id_Width : Positive range 1 .. 16 := 4;

      Endpoints : Positive range 1 .. 127 := 1;
      Depth : Positive := 16;
      Flit_Width : Positive range 32 .. 64 := 32;
   end record;

   type Bus_Input is record
      Aresetn : Boolean := True;
      Awvalid, Awlock, Wvalid, Bready, Arvalid, Arlock, Rready : Boolean := False;
      Wlast : Boolean := True;
      Awaddr, Araddr, Wdata : Word := 0;
      Wstrb : Word := 15;
      Awlen, Arlen, Awid, Arid : Natural := 0;
      Awsize, Arsize : Natural := 2;
      Awburst, Arburst : Natural := 1;
   end record;

   type Bus_Output is record
      Awready, Wready, Arready, Bvalid, Rvalid, Rlast : Boolean := False;
      Bid, Rid, Bresp, Rresp : Natural := 0;
      Rdata : Word := 0;
   end record;

   type Core_Input is record
      Incoming_Valid, Incoming_Last, Outgoing_Ready : Network_Flags := (others => False);
      Incoming_Flit : Network_Flits := (others => 0);
   end record;

   type Core_Output is record
      IRQ : Boolean := False;
      Incoming_Ready, Outgoing_Valid, Outgoing_Last : Network_Flags := (others => False);
      Outgoing_Flit : Network_Flits := (others => 0);
   end record;

   type Model is private;

   --  Configure a fresh device and validate the address window.
   procedure Initialize (Device : in out Model; Config : Configuration := (others => <>));

   --  Return sampled bus and peripheral outputs, then advance one clock edge.
   procedure Tick
     (Device  : in out Model;
      Signals : Bus_Input;
      Inputs  : Core_Input;
      Reply   : out Bus_Output;
      Outputs : out Core_Output);

private
   type Flit is record
      Data : Network_Word;
      Last : Boolean;
   end record;
   package Flit_Queues is new Ada.Containers.Vectors (Positive, Flit);
   type Endpoint is record
      TX, TX_Stage, RX, RX_Stage : Flit_Queues.Vector;
      TX_Left, RX_Remaining : Natural := 0;
      Discard, Enabled, Data_Locked, Control_Valid : Boolean := False;
      Control : Network_Word := 0;
      Selected_Control, Selected_Query, Enabled_Before_Access : Boolean := False;
   end record;
   type Endpoint_Array is array (Endpoint_Index) of Endpoint;
   type Burst_State is record
      Active, Valid : Boolean := False;
      Start : Word := 0;
      Count : Positive := 1;
      Index, Size, Kind, Id, Response : Natural := 0;
   end record;

   type Port_State is record
      AW, AR : Burst_State;
      W_Full, Wlast : Boolean := False;
      Wdata, Wstrb : Word := 0;
      Response : Bus_Output;
   end record;

   type Core_State is record
      Ports : Endpoint_Array;
   end record;

   type Model is record
      Config : Configuration;
      Window : Interfaces.Unsigned_64 := 0;
      Port : Port_State;
      Core : Core_State;
   end record;
end Peripheral_Design;
