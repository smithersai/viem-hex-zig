const std = @import("std");
const viem = @import("viem_hex");

pub fn main() !void {
    const a = std.heap.page_allocator;
    const quantity = try viem.numberToHex(a, 10, null);
    defer a.free(quantity);
    const bytes = try viem.hexToBytes(a, quantity);
    defer a.free(bytes);
    const data = try viem.bytesToHex(a, bytes, null);
    defer a.free(data);
    std.debug.print("quantity={s} data={s}\n", .{ quantity, data });
}
