// Copyright (c) 2020-2024 by the author(s)
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
// The above copyright notice and this permission notice shall be included in
// all copies or substantial portions of the Software.
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
// THE SOFTWARE.
// Author(s):
// Paco Reina Campo <pacoreinacampo@queenfield.tech>

package tl;

import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Deque;
import java.util.List;

/** MPI functional model for the TL certification. */
public final class peripheral_design extends RegisterWindow {
  public peripheral_design() {
    this(0, 1, 16, 32);
  }

  private static final int STRIDE = 0x2000;
  public static final class Flit {
    public final long data;
    public final boolean last;

    public Flit(long data, boolean last) {
      this.data = data;
      this.last = last;
    }
  }

  private static final class Endpoint {
    final Deque<Flit> tx = new ArrayDeque<>();
    final Deque<Flit> rx = new ArrayDeque<>();
    final List<Flit> txStaging = new ArrayList<>();
    final List<Flit> rxStaging = new ArrayList<>();
    Flit control;
    boolean enabled, discard, dataLocked;
    int txLeft, rxLeft;
  }

  private final int depth, width;
  private final Endpoint[] endpoints;
  private final Flit[] incoming;
  private final boolean[] outgoingReady;

  public peripheral_design(long baseAddress, int endpointCount, int depth, int width) {
    super(baseAddress, (long) endpointCount * STRIDE + 8);
    if (endpointCount < 1 || endpointCount > 127 || depth < 1 || width < 32 || width > 64) {
      throw new IllegalArgumentException("Invalid MPI configuration");
    }
    this.depth = depth;
    this.width = width;
    endpoints = new Endpoint[endpointCount];
    incoming = new Flit[endpointCount];
    outgoingReady = new boolean[endpointCount];
    reset();
  }

  @Override
  public void reset() {
    Arrays.setAll(endpoints, unused -> new Endpoint());
  }

  public void network(int index, Flit input, boolean ready) {
    if (input != null && width < 64 && (input.data >>> width) != 0) {
      throw new IllegalArgumentException("Flit exceeds the configured width");
    }
    incoming[index] = input;
    outgoingReady[index] = ready;
  }

  private static boolean isQuery(Endpoint ep, Flit flit) {
    return ep.rxStaging.isEmpty() && !ep.discard && flit != null && flit.last &&
        ((flit.data >>> 24) & 7) == 7 && (flit.data & 1) == 0;
  }

  public boolean incomingReady(int index) {
    Endpoint ep = endpoints[index];
    return isQuery(ep, incoming[index]) ? ep.control == null :
        ep.discard || ep.rx.size() + ep.rxStaging.size() < depth;
  }

  public Flit outgoing(int index) {
    Endpoint ep = endpoints[index];
    return !ep.dataLocked && ep.control != null ? ep.control : ep.tx.peekFirst();
  }

  public boolean irq() {
    return Arrays.stream(endpoints).anyMatch(ep -> !ep.rx.isEmpty());
  }

  @Override
  public void advance() {
    for (int i = 0; i < endpoints.length; i++) {
      Endpoint ep = endpoints[i];
      Flit offered = outgoing(i);
      Flit input = incoming[i];
      boolean accept = input != null && incomingReady(i);
      if (offered != null) {
        if (!ep.dataLocked && ep.control == offered) {
          if (outgoingReady[i]) {
            ep.control = null;
          }
        } else {
          ep.dataLocked = !outgoingReady[i] || !offered.last;
          if (outgoingReady[i]) {
            ep.tx.removeFirst();
          }
        }
      }
      if (!accept) {
        continue;
      }
      if (isQuery(ep, input)) {
        long destination = (input.data >>> 27) & 31;
        long source = (input.data >>> 19) & 31;
        long payload = input.data & ~((31L << 27) | (31L << 19) | 3);
        ep.control = new Flit(payload | (source << 27) | (destination << 19) |
            (ep.enabled ? 3 : 1), true);
      } else if (ep.discard) {
        ep.discard = !input.last;
      } else if (ep.rxStaging.size() == depth - 1 && !input.last) {
        ep.rxStaging.clear();
        ep.discard = true;
      } else {
        ep.rxStaging.add(input);
        if (input.last) {
          ep.rx.addAll(ep.rxStaging);
          ep.rxStaging.clear();
        }
      }
    }
  }

  @Override
  protected boolean mapped(long offset) {
    return offset == 0 || offset >= STRIDE && (offset % STRIDE == 0 || offset % STRIDE == 4);
  }

  @Override
  protected boolean validRead(long offset, int lanes) {
    return offset == 0 || offset % STRIDE != 0 || lanes == 15;
  }

  @Override
  protected long readRegister(long offset, boolean consume) {
    if (offset == 0) {
      return endpoints.length;
    }
    Endpoint ep = endpoints[(int) (offset / STRIDE) - 1];
    if (offset % STRIDE == 4) {
      return (!ep.rx.isEmpty() ? 1 : 0) | (!ep.tx.isEmpty() || ep.control != null ? 2 : 0);
    }
    if (ep.rxLeft != 0) {
      Flit flit = consume ? ep.rx.removeFirst() : ep.rx.getFirst();
      if (consume) {
        ep.rxLeft--;
      }
      return flit.data & WORD;
    }
    int length = 0;
    for (Flit flit : ep.rx) {
      length++;
      if (flit.last) {
        if (consume) {
          ep.rxLeft = length;
        }
        return length;
      }
    }
    return 0;
  }

  @Override
  protected boolean writeRegister(long offset, long data, long mask, boolean commit) {
    if (offset == 0) {
      return false;
    }
    Endpoint ep = endpoints[(int) (offset / STRIDE) - 1];
    if (offset % STRIDE == 4) {
      if (commit && (mask & 255) != 0) {
        ep.enabled = true;
      }
      return true;
    }
    if (mask != WORD || ep.txLeft == 0 && (data < 1 || data > depth - ep.tx.size())) {
      return false;
    }
    if (commit) {
      if (ep.txLeft == 0) {
        ep.txLeft = (int) data;
      } else {
        ep.txStaging.add(new Flit(data, --ep.txLeft == 0));
        if (ep.txLeft == 0) {
          ep.tx.addAll(ep.txStaging);
          ep.txStaging.clear();
        }
      }
    }
    return true;
  }
}

abstract class RegisterWindow {
  public static final int OKAY = 0;
  public static final int SLVERR = 2;
  public static final int DECERR = 3;
  protected static final long WORD = 0xffff_ffffL;
  protected final long baseAddress;
  private final long windowBytes;

  protected RegisterWindow(long baseAddress, long windowBytes) {
    if (baseAddress < 0 || (baseAddress & 3) != 0 ||
        windowBytes < 4 || windowBytes > 0x1_0000_0000L - baseAddress) {
      throw new IllegalArgumentException("Invalid register window");
    }
    this.baseAddress = baseAddress;
    this.windowBytes = windowBytes;
  }

  public static final class Response {
    public final long data;
    public final int code;

    Response(long data, int code) {
      this.data = data & WORD;
      this.code = code;
    }
  }

  /** Expand the four byte enables in little-endian order. */
  protected static long byteMask(int lanes) {
    long mask = 0;
    for (int lane = 0; lane < 4; lane++) {
      if ((lanes & (1 << lane)) != 0) {
        mask |= 0xffL << (8 * lane);
      }
    }
    return mask;
  }

  protected static long merge(long oldValue, long data, long mask) {
    return (oldValue & ~mask) | (data & mask);
  }

  protected static int lanes(long address, int size) {
    if (address < 0 || address > WORD || size < 0 || size > 2 ||
        (address & ((1 << size) - 1)) != 0) {
      return 0;
    }
    return ((1 << (1 << size)) - 1) << (address & 3);
  }

  protected boolean mapped(long offset) {
    return true;
  }

  protected boolean validRead(long offset, int lanes) {
    return true;
  }

  protected abstract long readRegister(long offset, boolean consume);
  protected abstract boolean writeRegister(long offset, long data, long mask, boolean commit);
  public abstract void reset();
  public void advance() {}

  /** Inspect or commit an access. Preview can never consume or update peripheral state. */
  public final Response access(long address, boolean write, long data, int strobe, boolean commit) {
    long offset = (address - baseAddress) & ~3L;
    if (address < baseAddress || address >= baseAddress + windowBytes || !mapped(offset)) {
      return new Response(0, DECERR);
    }
    if (strobe < 0 || strobe > 15 || write && (data & ~WORD) != 0) {
      return new Response(0, SLVERR);
    }
    long mask = byteMask(strobe);
    if (!write) {
      if (!validRead(offset, strobe)) {
        return new Response(0, SLVERR);
      }
      return new Response(mask == 0 ? 0 : readRegister(offset, commit) & mask, OKAY);
    }
    return new Response(0, mask == 0 || writeRegister(offset, data, mask, commit) ? OKAY : SLVERR);
  }

  public final long inspect(long offset) {
    Response response = access(baseAddress + offset, false, 0, 15, false);
    if (response.code != OKAY) {
      throw new IllegalArgumentException("Unmapped register");
    }
    return response.data;
  }


  /** TileLink UL accepts a single A request and holds D until the initiator is ready. */
  public static final class Bus {
    private final RegisterWindow core;
    private final int sourceLimit;
    private Output response;

    public static final class Request {
      public boolean valid, corrupt, responseReady;
      public int opcode = 4, size = 2, param, source, mask = 15;
      public long address, data;
    }

    public static final class Output {
      public boolean ready, valid, denied, corrupt;
      public int opcode, size, source;
      public long data;
    }

    public Bus(RegisterWindow core, int sourceWidth) {
      if (sourceWidth < 1 || sourceWidth > 16) {
        throw new IllegalArgumentException("Invalid source width");
      }
      this.core = core;
      sourceLimit = 1 << sourceWidth;
    }

    public Output tick(Request request, boolean reset) {
      Output out = new Output();
      if (reset) {
        response = null;
        core.reset();
        return new Output();
      }
      core.advance();
      out.ready = response == null;
      if (response != null) {
        out.valid = true;
        out.denied = response.denied;
        out.corrupt = response.corrupt;
        out.opcode = response.opcode;
        out.size = response.size;
        out.source = response.source;
        out.data = response.data;
        if (request.responseReady) {
          response = null;
        }
      }
      if (out.ready && request.valid) {
        int selected = lanes(request.address, request.size);
        boolean read = request.opcode == 4;
        boolean full = request.opcode == 0;
        boolean partial = request.opcode == 1;
        boolean valid = selected != 0 && request.param == 0 && !request.corrupt &&
            request.source >= 0 && request.source < sourceLimit &&
            ((read || full) && request.mask == selected || partial && (request.mask & ~selected) == 0);
        Response result = valid ? core.access(request.address, !read, request.data, request.mask, true)
            : new Response(0, SLVERR);
        response = new Output();
        response.valid = true;
        response.denied = result.code != OKAY;
        response.corrupt = response.denied && read;
        response.opcode = read ? 1 : 0;
        response.size = request.size;
        response.source = request.source;
        response.data = result.data;
      }
      return out;
    }
  }
}
