%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%% Copyright (c) 2020-2024 by the author(s)                                      ##
%%                                                                               ##
%% Permission is hereby granted, free of charge, to any person obtaining a copy  ##
%% of this software and associated documentation files (the "Software"), to deal ##
%% in the Software without restriction, including without limitation the rights  ##
%% to use, copy, modify, merge, publish, distribute, sublicense, and/or sell     ##
%% copies of the Software, and to permit persons to whom the Software is         ##
%% furnished to do so, subject to the following conditions:                      ##
%%                                                                               ##
%% The above copyright notice and this permission notice shall be included in    ##
%% all copies or substantial portions of the Software.                           ##
%%                                                                               ##
%% THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR    ##
%% IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,      ##
%% FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE   ##
%% AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER        ##
%% LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, ##
%% OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN     ##
%% THE SOFTWARE.                                                                 ##
%%                                                                               ##
%% ============================================================================= ##
%% Author(s):                                                                    ##
%%   Paco Reina Campo <pacoreinacampo@queenfield.tech>                           ##
%%                                                                               ##
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

classdef peripheral_design < handle
    % Cycle-based MPI endpoint with the HDL discovery and packet registers.
    % Supply one entry per NoC endpoint, starting at endpoint zero.
    % Tick returns pre-edge outputs and then commits the bus and NoC handshakes.

    properties (Constant)
        ENDPOINT_STRIDE = 8192;
        REG_DATA = 0;
        REG_STATUS = 4;
    end

    properties (SetAccess = private)
        base_addr
        endpoint_count
        depth
        flit_width
    end

    properties (Access = private)
        window_size
        endpoints
    end

    methods (Access = private)
        function configure(obj, base_addr, endpoint_count, depth, flit_width)
            validateattributes(endpoint_count, {'numeric'}, {'scalar','integer','>=',1,'<=',127});
            validateattributes(depth, {'numeric'}, {'scalar','integer','positive'});
            validateattributes(flit_width, {'numeric'}, {'scalar','integer','>=',32,'<=',64});
            obj.window_size = double(endpoint_count) * obj.ENDPOINT_STRIDE + 8;
            validateattributes(base_addr, {'numeric'}, {'scalar','integer','nonnegative', ...
                '<=',2^32 - obj.window_size});
            assert(mod(base_addr, 4) == 0, 'MPI:Config', 'Base address must be word aligned');
            obj.base_addr = double(base_addr);
            obj.endpoint_count = double(endpoint_count);
            obj.depth = double(depth);
            obj.flit_width = double(flit_width);
            obj.reset_core();
        end

        function reset_core(obj)
            ep = struct('tx', uint64([]), 'tx_last', false(1,0), 'tx_stage', uint64([]), 'tx_left', 0, ...
                'rx', uint64([]), 'rx_last', false(1,0), 'rx_stage', uint64([]), 'rx_remaining', 0, ...
                'discard', false, 'enabled', false, 'data_locked', false, 'control', uint64([]));
            obj.endpoints = repmat(ep, 1, obj.endpoint_count);
        end

        function offset = decode(obj, address)
            address = double(address);
            assert(isscalar(address) && isfinite(address) && address == floor(address) && ...
                address >= obj.base_addr && address < obj.base_addr + obj.window_size, ...
                'MPI:Decode', 'Unmapped register address');
            offset = 4 * floor((address - obj.base_addr) / 4);
            reg = mod(offset, obj.ENDPOINT_STRIDE);
            assert(offset == 0 || (offset >= obj.ENDPOINT_STRIDE && any(reg == [obj.REG_DATA obj.REG_STATUS])), ...
                'MPI:Decode', 'Unmapped register address');
        end

        function data = read_word(obj, address, lanes, commit)
            if nargin < 3
                lanes = 15;
            end
            if nargin < 4
                commit = true;
            end
            offset = obj.decode(address);
            mask = obj.byte_mask(lanes);
            if offset == 0
                data = bitand(uint32(obj.endpoint_count), mask);
                return;
            end
            index = floor(offset / obj.ENDPOINT_STRIDE);
            ep = obj.endpoints(index);
            if mod(offset, obj.ENDPOINT_STRIDE) == obj.REG_STATUS
                flags = ~isempty(ep.rx) + 2 * (~isempty(ep.tx) || ~isempty(ep.control));
                data = bitand(uint32(flags), mask);
                return;
            end
            assert(lanes == 15, 'MPI:Access', 'Packet DATA requires a full register read');
            if ep.rx_remaining > 0
                data = uint32(bitand(ep.rx(1), uint64(4294967295)));
                ep.rx(1) = [];
                ep.rx_last(1) = [];
                ep.rx_remaining = ep.rx_remaining - 1;
            else
                length = find(ep.rx_last, 1, 'first');
                if isempty(length)
                    length = 0;
                end
                data = uint32(length);
                ep.rx_remaining = length;
            end
            if commit
                obj.endpoints(index) = ep;
            end
        end

        function write_word(obj, address, data, strobe, commit)
            if nargin < 4
                strobe = 15;
            end
            if nargin < 5
                commit = true;
            end
            offset = obj.decode(address);
            obj.byte_mask(strobe);
            validateattributes(data, {'numeric'}, {'scalar','real','finite','integer','>=',0,'<=',4294967295});
            if strobe == 0
                return;
            end
            assert(offset ~= 0, 'MPI:Access', 'Discovery is a read-only register');
            index = floor(offset / obj.ENDPOINT_STRIDE);
            ep = obj.endpoints(index);
            if mod(offset, obj.ENDPOINT_STRIDE) == obj.REG_STATUS
                ep.enabled = ep.enabled || bitget(uint32(strobe), 1) ~= 0;
            else
                assert(strobe == 15, 'MPI:Access', 'Packet DATA requires all four byte lanes');
                if ep.tx_left == 0
                    % Reserve the complete packet before accepting any payload.
                    assert(data >= 1 && data <= obj.depth - numel(ep.tx), 'MPI:Access', ...
                        'Invalid packet length or insufficient FIFO capacity');
                    ep.tx_left = double(data);
                else
                    ep.tx_stage(end + 1) = uint64(data);
                    ep.tx_left = ep.tx_left - 1;
                    if ep.tx_left == 0
                        ep.tx = [ep.tx ep.tx_stage];
                        ep.tx_last = [ep.tx_last false(1, numel(ep.tx_stage) - 1) true];
                        ep.tx_stage = uint64([]);
                    end
                end
            end
            if commit
                obj.endpoints(index) = ep;
            end
        end

        function values = port_values(obj, values, maximum)
            if isempty(values)
                values = zeros(1, obj.endpoint_count, 'uint64');
                return;
            end
            validateattributes(values, {'numeric','logical'}, ...
                {'vector','real','finite','integer','nonnegative','numel',obj.endpoint_count});
            assert(all(values <= maximum), 'MPI:Input', 'NoC endpoint value exceeds its signal width');
            values = reshape(uint64(values), 1, []);
        end

        function [out, network] = network_outputs(obj, out, reset, s)
            n = obj.endpoint_count;
            flit_mask = bitshift(intmax('uint64'), obj.flit_width - 64);
            network.valid = logical(obj.port_values(s.noc_in_valid, uint64(1)));
            network.last = logical(obj.port_values(s.noc_in_last, uint64(1)));
            network.flit = obj.port_values(s.noc_in_flit, flit_mask);
            network.ready = logical(obj.port_values(s.noc_out_ready, uint64(1)));
            network.control = false(1,n);
            network.query = false(1,n);
            network.enabled = false(1,n);

            out.irq = false;
            out.noc_in_ready = false(1,n);
            out.noc_out_valid = false(1,n);
            out.noc_out_last = false(1,n);
            out.noc_out_flit = zeros(1,n,'uint64');
            if reset
                return;
            end

            % Capture discovery status and output selection before applying the bus access.
            for i = 1:n
                ep = obj.endpoints(i);
                flit = network.flit(i);
                query = network.valid(i) && isempty(ep.rx_stage) && ~ep.discard && network.last(i) && ...
                    bitand(bitshift(flit, -24), uint64(7)) == 7 && bitget(flit, 1) == 0;
                control = ~isempty(ep.control) && ~ep.data_locked;
                if control
                    out.noc_out_flit(i) = ep.control;
                    out.noc_out_valid(i) = true;
                    out.noc_out_last(i) = true;
                elseif ~isempty(ep.tx)
                    out.noc_out_flit(i) = ep.tx(1);
                    out.noc_out_valid(i) = true;
                    out.noc_out_last(i) = ep.tx_last(1);
                end
                if query
                    out.noc_in_ready(i) = isempty(ep.control);
                else
                    out.noc_in_ready(i) = ep.discard || numel(ep.rx) + numel(ep.rx_stage) < obj.depth;
                end
                out.irq = out.irq || ~isempty(ep.rx);
                network.control(i) = control;
                network.query(i) = query;
                network.enabled(i) = ep.enabled;
            end
        end

        function advance(obj, out, network)
            for i = 1:obj.endpoint_count
                ep = obj.endpoints(i);
                if out.noc_out_valid(i)
                    if network.control(i)
                        if network.ready(i)
                            ep.control = uint64([]);
                        end
                    else
                        % Preserve the data selection through a stall and through the end of its packet.
                        ep.data_locked = ~(network.ready(i) && out.noc_out_last(i));
                        if network.ready(i)
                            ep.tx(1) = [];
                            ep.tx_last(1) = [];
                        end
                    end
                end
                if network.valid(i) && out.noc_in_ready(i)
                    flit = network.flit(i);
                    if network.query(i)
                        dest = bitand(bitshift(flit, -27), uint64(31));
                        source = bitand(bitshift(flit, -19), uint64(31));
                        fields = bitor(bitor(bitshift(uint64(31), 27), bitshift(uint64(31), 19)), uint64(3));
                        swapped = bitor(bitshift(source, 27), bitshift(dest, 19));
                        ep.control = bitor(bitand(flit, bitcmp(fields)), ...
                            bitor(swapped, uint64(2 * network.enabled(i) + 1)));
                    elseif ep.discard
                        ep.discard = ~network.last(i);
                    elseif numel(ep.rx_stage) == obj.depth - 1 && ~network.last(i)
                        % Drop only the oversized packet and discard input through LAST.
                        ep.rx_stage = uint64([]);
                        ep.discard = true;
                    else
                        ep.rx_stage(end + 1) = flit;
                        if network.last(i)
                            ep.rx = [ep.rx ep.rx_stage];
                            ep.rx_last = [ep.rx_last false(1, numel(ep.rx_stage) - 1) true];
                            ep.rx_stage = uint64([]);
                        end
                    end
                end
                obj.endpoints(i) = ep;
            end
        end
    end

    properties (Constant)
        ADDRESS_BITS = 32;
        DATA_BITS = 32;
        MASK_BITS = 4;
        PUT_FULL_DATA = 0;
        PUT_PARTIAL_DATA = 1;
        GET = 4;
        ACCESS_ACK = 0;
        ACCESS_ACK_DATA = 1;
    end

    properties (SetAccess = private)
        source_width
    end

    properties (Access = private)
        response = []
    end

    methods
        % Initialize the MPI endpoint and the TileLink UL interface state.
        function obj = peripheral_design(base_addr, source_width, endpoint_count, depth, flit_width)
            if nargin < 1
                base_addr = 0;
            end
            if nargin < 2
                source_width = 4;
            end
            if nargin < 3
                endpoint_count = 1;
            end
            if nargin < 4
                depth = 16;
            end
            if nargin < 5
                flit_width = 32;
            end
            obj.configure(base_addr, endpoint_count, depth, flit_width);
            validateattributes(source_width, {'numeric'}, {'scalar', 'integer', '>=', 1, '<=', 16});
            obj.source_width = source_width;
        end

        % Validate an A-channel request and keep the D-channel response stable until accepted.
        function o = tick(obj, varargin)
            s = obj.inputs(struct('a_valid', false, 'a_opcode', 4, 'a_param', 0, 'a_size', 2, ...
                'a_source', 0, 'a_address', 0, 'a_mask', 15, 'a_data', 0, 'a_corrupt', false, ...
                'd_ready', false, 'reset', false, ...
                'noc_in_valid', [], 'noc_in_last', [], 'noc_in_flit', [], 'noc_out_ready', []), varargin{:});
            if s.reset
                obj.response = [];
                obj.reset_core();
            end
            o = struct('a_ready', ~s.reset && isempty(obj.response), 'd_valid', ~isempty(obj.response), ...
                'd_opcode', 0, 'd_param', 0, 'd_size', 0, 'd_source', 0, 'd_sink', 0, ...
                'd_denied', false, 'd_data', uint32(0), 'd_corrupt', false);
            [o, network] = obj.network_outputs(o, s.reset, s);
            if ~isempty(obj.response)
                names = fieldnames(obj.response);
                for k = 1:numel(names)
                    n = names{k};
                    o.(n) = obj.response.(n);
                end
            end
            if s.reset
                return;
            end
            if o.d_valid && s.d_ready
                obj.response = [];
            end
            if s.a_valid && o.a_ready
                d = uint32(0);
                denied = false;
                get = s.a_opcode == obj.GET;
                try
                    m = obj.lanes(s.a_address, s.a_size);
                    obj.byte_mask(s.a_mask);
                    assert(s.a_param == 0 && ~s.a_corrupt && s.a_source >= 0 && ...
                        s.a_source<2^obj.source_width && s.a_source == floor(s.a_source), ...
                        'MPI:Access', 'Invalid TileLink request');
                    if any(s.a_opcode == [obj.GET obj.PUT_FULL_DATA])
                        assert(s.a_mask == m, 'MPI:Access', 'Invalid full-transfer mask');
                    elseif s.a_opcode == obj.PUT_PARTIAL_DATA
                        assert(bitand(uint32(s.a_mask), bitcmp(m)) == 0, 'MPI:Access', 'Partial mask outside transfer lanes');
                    else
                        error('MPI:Access', 'Unsupported TL-UL opcode');
                    end
                    if get
                        d = obj.read_word(s.a_address, m);
                    else
                        obj.write_word(s.a_address, s.a_data, s.a_mask);
                    end
                catch exc
                    if ~obj.is_bus_error(exc)
                        rethrow(exc);
                    end
                    denied = true;
                end
                % Hold D payload until the receiver accepts it.
                obj.response = struct('d_opcode', double(get), 'd_size', s.a_size, 'd_source', s.a_source, ...
                    'd_denied', denied, 'd_data', d, 'd_corrupt', denied && get);
            end
            obj.advance(o, network);
        end
    end

    methods (Static, Access = private)
        function s = inputs(s, varargin)
            if numel(varargin) == 1 && isstruct(varargin{1})
                t = varargin{1};
                assert(isscalar(t), 'MPI:Input', 'Expected scalar structure');
                names = fieldnames(t);
                for k = 1:numel(names)
                    n = names{k};
                    assert(isfield(s, n), 'MPI:Input', 'Unknown field: %s', n);
                    s.(n) = t.(n);
                end
            else
                assert(mod(numel(varargin), 2) == 0, 'MPI:Input', 'Expected name/value pairs');
                for k = 1:2:numel(varargin)
                    n = char(varargin{k});
                    assert(isfield(s, n), 'MPI:Input', 'Unknown field: %s', n);
                    s.(n) = varargin{k+1};
                end
            end
        end

        function s = lanes(address, size_code)
            a = double(address);
            n = double(size_code);
            assert(isscalar(a) && isfinite(a) && a >= 0 && a <= 4294967295 && a == floor(a) && ...
                isscalar(n) && any(n == [0 1 2]) && mod(a, 2^n) == 0, 'MPI:Access', 'Unsupported size or alignment');
            s = uint32((2^(2^n)-1)*2^mod(a, 4));
        end

        function mask = byte_mask(strobe)
            validateattributes(strobe, {'numeric', 'logical'}, {'scalar', 'real', 'finite', 'integer', 'nonnegative', '<=', 15});
            mask = uint32(0);
            for k = 0:3
                if bitget(uint32(strobe), k+1)
                    mask = bitor(mask, bitshift(uint32(255), 8*k));
                end
            end
        end

        function yes = is_bus_error(exc)
            yes = strncmp(exc.identifier, 'MPI:', 4) || strncmp(exc.identifier, 'MATLAB:expected', 15) || ...
                strncmp(exc.identifier, 'MATLAB:validators:', 18) || strncmp(exc.identifier, 'Octave:invalid-input-arg', 24);
        end

        function n = wait_count(n)
            validateattributes(n, {'numeric'}, {'scalar', 'real', 'finite', 'integer', 'nonnegative'});
            n = double(n);
        end
    end
end
