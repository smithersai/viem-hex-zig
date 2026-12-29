const std = @import("std");
const api = @import("root.zig");
const t = std.testing;
const a = t.allocator;

fn expect(expected: []const u8, actual: anyerror![]u8) !void {
    const owned = try actual;
    defer a.free(owned);
    try t.expectEqualSlices(u8, expected, owned);
}

test "prefix, strict validity, empty data and zero have distinct meanings" {
    try t.expect(api.hasPrefix("0xGG"));
    try t.expect(!api.hasPrefix("0X12"));
    for ([_][]const u8{ "0x", "0x0", "0xA", "0xbcF" }) |text| try t.expect(api.isHex(text));
    try expect("", api.hexToBytes(a, "0x"));
    try expect("0x", api.bytesToHex(a, "", null));
    try t.expectError(error.InvalidHex, api.hexToU256("0x"));
    try t.expectEqual(0, try api.hexToU256("0x00"));
    try expect("0x0", api.numberToHex(a, 0, null));
}

test "invalid digits cannot pass through padding or integer parsing" {
    for ([_][]const u8{ "", "0", "aa", "0X12", "0x+1", "0x1_2", "0xg", "0x01g", "0xab\n", "0x\x00", "0xé" }) |text| {
        try t.expect(!api.isHex(text));
        try t.expectError(error.InvalidHex, api.hexToBytes(a, text));
        try t.expectError(error.InvalidHex, api.hexToU256(text));
        try t.expectError(error.InvalidHex, api.padHex(a, text, 32, .left));
    }
}

test "odd digits are padded at the front before byte decoding" {
    try expect("\x01", api.hexToBytes(a, "0x1"));
    try expect("\x0a\xbc", api.hexToBytes(a, "0xaBc"));
    try expect("\x00\x01\x1f", api.hexToBytes(a, "0x0011f"));
    try expect("\x00\xab", api.hexToBytes(a, "0x00AB"));
}

test "padding retains case, direction and existing zeroes" {
    try expect("0x000aBF", api.padHex(a, "0x0aBF", 3, .left));
    try expect("0xABc0", api.padHex(a, "0xABc", 2, .right));
    try expect("0x", api.padHex(a, "0x", 0, .left));
    try t.expectError(error.SizeOverflow, api.padHex(a, "0x0", 0, .left));
    try t.expectError(error.SizeOverflow, api.padHex(a, "0x001", 1, .right));
    const padded = try api.padHex(a, "0xa", 65535, .left);
    defer a.free(padded);
    try t.expectEqual(131072, padded.len);
    try t.expectEqualStrings("0a", padded[padded.len - 2 ..]);
}

test "quantity width and data width use opposite ends" {
    try expect("0xff", api.numberToHex(a, 255, 0));
    try expect("0xff", api.numberToHex(a, 255, 1));
    try expect("0x00ff", api.numberToHex(a, 255, 2));
    try expect("0xff00", api.bytesToHex(a, "\xff", 2));
    try expect("0x00ff", api.bytesToHex(a, "\x00\xff", 2));
    try t.expectError(error.SizeOverflow, api.numberToHex(a, 256, 1));
    try t.expectError(error.SizeOverflow, api.bytesToHex(a, "\x00", 0));
}

test "quantities up to and beyond the 256-bit boundary" {
    const max = std.math.maxInt(u256);
    const digits = "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff";
    try expect("0x" ++ digits, api.numberToHex(a, max, 32));
    try expect("0x00" ++ digits, api.numberToHex(a, max, 33));
    try t.expectError(error.SizeOverflow, api.numberToHex(a, max, 31));
    try t.expectEqual(max, try api.hexToU256("0x00" ++ digits));
    try t.expectError(error.ValueTooLarge, api.hexToU256("0x1" ++ digits));
}

test "all single bytes round trip without losing leading zeros" {
    for (0..256) |n| {
        const bytes = [_]u8{@intCast(n)};
        const encoded = try api.bytesToHex(a, &bytes, null);
        defer a.free(encoded);
        try t.expectEqual(4, encoded.len);
        try expect(&bytes, api.hexToBytes(a, encoded));
        try t.expectEqual(@as(u256, n), try api.hexToU256(encoded));
    }
}

fn exercise(allocator: std.mem.Allocator) !void {
    const bytes = try api.hexToBytes(allocator, "0xABC");
    defer allocator.free(bytes);
    const data = try api.bytesToHex(allocator, bytes, 32);
    defer allocator.free(data);
    const quantity = try api.numberToHex(allocator, try api.hexToU256("0xABC"), 32);
    defer allocator.free(quantity);
    const padded = try api.padHex(allocator, "0xABC", 32, .left);
    defer allocator.free(padded);
}

test "every allocation failure releases intermediate and result buffers" {
    try t.checkAllAllocationFailures(a, exercise, .{});
}

test "RLP and viem use the same Voltaire source in one consumer" {
    const primitives = @import("primitives");
    const payload = try api.hexToBytes(a, "0x80");
    defer a.free(payload);
    const encoded = try primitives.Rlp.encodeBytes(a, payload);
    defer a.free(encoded);
    try expect("0x8180", api.bytesToHex(a, encoded, null));
    try t.expect(primitives.Hex.isHex("0x8180"));
}
