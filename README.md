# viem hex conversions for Zig

Encode the number ten as an Ethereum RPC quantity (`0xa`) or as one byte
of data (`0x0a`). The difference matters when a caller compares serialized
values. This package adapts [Voltaire's hex primitives](https://github.com/evmts/voltaire/blob/40abca269be10b3ff8456984564ec355f9521059/packages/voltaire-zig/src/primitives/Hex/Hex.zig)
to a typed subset of viem.

## Try it

Use Zig 0.17.1, Git and a fresh directory on Linux x86-64. The first build
needs network access to fetch the pinned Voltaire repository and its
dependencies. It can take several minutes. Node is only needed for the
comparison suite.

```sh
git clone https://github.com/smithersai/viem-hex-zig.git
cd viem-hex-zig
zig build example
zig build test --summary all
```

Expect this line on standard error and ten passing tests.

```text
quantity=0xa data=0x0a
```

## Choose the representation

The [example](examples/demo.zig) converts a quantity to bytes and back to a
data string. All text inputs to converters need a lowercase `0x` prefix
and ASCII hex digits. Each returned slice is a fresh allocation. Free it
with the same allocator, including for empty data. Inputs remain yours.

| Operation | Example | Result |
|---|---|---|
| `isHex(text)` | `"0x"` | `true` |
| `hasPrefix(text)` | `"0xzz"` | `true` for viem's loose prefix check. Use `isHex` to validate digits. |
| `hexToBytes(a, text)` | `"0xabc"` | Two bytes, `0x0a` and `0xbc` |
| `hexToU256(text)` | `"0xff"` | `255` |
| `numberToHex(a, n, size)` | `10, 2` | `"0x000a"` |
| `bytesToHex(a, bytes, size)` | `"\x0a", 2` | `"0x0a00"` |
| `padHex(a, text, size, dir)` | `"0xF", 2, .right` | `"0xF000"` |

Widths are byte counts from 0 through 65,535. Pass `null` to omit a
width for numbers or bytes. Numbers use minimal digits when their size is
zero or omitted. Bytes always retain both digits of each byte. Use size
32 and `.left` to request viem's default padding. Padding preserves case.

Malformed text returns `error.InvalidHex`, including an empty quantity.
Empty data decodes to zero bytes. An integer exceeding 256 bits returns
`error.ValueTooLarge`. A width that would truncate returns
`error.SizeOverflow`. Allocations can fail with `error.OutOfMemory`.

The API accepts unsigned 256-bit integers and raw bytes. Choose the
function from the input type instead of relying on JavaScript coercion.
Signed values, floating point inputs, arbitrary precision integers,
truncation, implicit text encoding and JavaScript error objects remain
outside this contract. Some viem operations accept malformed input.
These converters always validate before decoding or padding.

## Use a separate consumer

From the parent of the clone, make a sibling project.

```sh
mkdir hex_consumer
cd hex_consumer
zig init
```

Insert the following entry inside `.dependencies` in `build.zig.zon`.

```zig
.viem_hex = .{ .path = "../viem-hex-zig" },
```

In `build.zig`, after the declaration of `exe`, add the import.

```zig
const dep = b.dependency("viem_hex", .{ .target = target, .optimize = optimize });
exe.root_module.addImport("viem_hex", dep.module("viem_hex"));
```

Replace `src/main.zig` in the consumer with this program.

```zig
const std = @import("std");
const viem = @import("viem_hex");

pub fn main() !void {
    const a = std.heap.page_allocator;
    const text = try viem.numberToHex(a, 255, 2);
    defer a.free(text);
    std.debug.print("{s}\n", .{text});
}
```

Run `zig build run` in `hex_consumer`. Expect `0x00ff` on standard error.
Change the width from 2 to 1 and rerun to see `0xff`. Restore the
original width and check for `0x00ff` again.

## Share Voltaire with another converter

Use one dependency instance for both modules. This allows Zig to compile
Voltaire's Hex source once, including when a converter uses RLP. In the
same consumer, add this line after the existing import in `build.zig`.

```zig
exe.root_module.addImport("primitives", dep.module("voltaire_primitives"));
```

Add this code at the end of `main`, before the closing brace.

```zig
const primitives = @import("primitives");
const encoded = try primitives.Rlp.encodeBytes(a, &.{0x80});
defer a.free(encoded);
const rendered = try viem.bytesToHex(a, encoded, null);
defer a.free(rendered);
std.debug.print("{s}\n", .{rendered});
```

Run `zig build run`. Expect these two lines on standard error.

```text
0x00ff
0x8180
```

The second module exposes the primitives at the exact upstream revision
in [the manifest](build.zig.zon). Use its public exports directly.
Creating a second module from a path inside that package can give a
single file two owners in Zig.

To upgrade from [7a1fc77](https://github.com/smithersai/viem-hex-zig/commit/7a1fc77181b69a070cc4fb906df93eb7136fdc56),
save the original sibling consumer and its output. Switch the library
revision, run the unchanged consumer and compare its output before
adding the RLP example. No file format or state migration is required.
Restore the original consumer and the old library together to roll back.
Run the width example again to confirm the original output.

## Verify the package

Return to `viem-hex-zig`. Use Node 24.22.2 and npm for the locked
reference packages. The Windows and macOS steps check compilation only.

```sh
zig fmt --check build.zig build.zig.zon src examples tests
zig build test -Doptimize=ReleaseSafe --summary all
zig build check -Dtarget=x86_64-windows
zig build check -Dtarget=aarch64-macos
npm ci --prefix tests --ignore-scripts --no-fund --no-audit --strict-peer-deps
zig build parity
git status --short
```

Expect ten tests to pass in ReleaseSafe, successful compilation for both
targets, and a clean checkout. [The comparison suite](tests/parity.mjs)
checks validation, byte order, both padding directions, numeric bounds and
errors for undersized outputs. It prints the following lines.

```text
Matched 9634 cases against viem 2.46.0
Matched 9634 cases against viem 2.55.2
Matched 9634 cases against viem 2.58.14
```

To undo the trial, remove only the two directories created in the fresh
parent directory, `hex_consumer` and `viem-hex-zig`. The example has no
persistent state.
