const std = @import("std");
const api = @import("viem_hex");
const Case = struct {
    op: enum { strict, loose, decode, integer, number, bytes, left, right },
    text: []const u8,
    size: ?u16 = null,
};

fn run(a: std.mem.Allocator, item: Case) ![]const u8 {
    const text = item.text;
    switch (item.op) {
        .strict => return if (api.isHex(text)) "true" else "false",
        .loose => return if (api.hasPrefix(text)) "true" else "false",
        .decode => return std.fmt.allocPrint(a, "{x}", .{try api.hexToBytes(a, text)}),
        .integer => return std.fmt.allocPrint(a, "{d}", .{try api.hexToU256(text)}),
        .number => return api.numberToHex(a, try std.fmt.parseInt(u256, text, 10), item.size),
        .bytes => return api.bytesToHex(a, text, item.size),
        .left, .right => return api.padHex(a, text, item.size.?, if (item.op == .left) .left else .right),
    }
}

pub fn main(init: std.process.Init) !void {
    const a = init.arena.allocator();
    var in_buf: [4096]u8 = undefined;
    var input = std.Io.File.stdin().readerStreaming(init.io, &in_buf);
    const bytes = try input.interface.allocRemaining(a, .limited(8 << 20));
    const cases = try std.json.parseFromSliceLeaky([]const Case, a, bytes, .{});
    var out_buf: [4096]u8 = undefined;
    var output = std.Io.File.stdout().writer(init.io, &out_buf);
    const w = &output.interface;
    try w.writeByte('[');
    for (cases, 0..) |item, i| {
        if (i != 0) try w.writeByte(',');
        const result = run(a, item) catch |err| switch (err) {
            error.SizeOverflow => "too-small",
            else => return err,
        };
        try std.json.Stringify.value(result, .{}, w);
    }
    try w.writeByte(']');
    try w.flush();
}
