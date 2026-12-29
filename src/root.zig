//! Typed viem conversions built on Voltaire. All returned mutable slices
//! belong to the caller, including an empty result. Sizes count bytes.
const std = @import("std");
const hex = @import("primitives").Hex;
const Allocator = std.mem.Allocator;

pub const Direction = enum { left, right };

/// The loose viem predicate. A prefix alone says nothing about the digits.
pub fn hasPrefix(text: []const u8) bool {
    return std.mem.startsWith(u8, text, "0x");
}

/// The strict viem predicate includes empty data and odd nibble counts.
pub fn isHex(text: []const u8) bool {
    return std.mem.eql(u8, text, "0x") or hex.isHex(text);
}

/// Decode validated data, interpreting a leading odd nibble as a low nibble.
pub fn hexToBytes(allocator: Allocator, text: []const u8) ![]u8 {
    if (!isHex(text)) return error.InvalidHex;
    if (text.len % 2 == 0) return hex.hexToBytes(allocator, text);
    const even = try std.mem.concat(allocator, u8, &.{ "0x0", text[2..] });
    defer allocator.free(even);
    return hex.hexToBytes(allocator, even);
}

/// Decode a nonempty, unsigned quantity that fits in 256 bits.
pub fn hexToU256(text: []const u8) !u256 {
    if (text.len <= 2 or !isHex(text)) return error.InvalidHex;
    return hex.hexToU256(text);
}

/// Pad a valid hex string to exactly size bytes, preserving case and zeros.
/// The viem default is 32 bytes. A smaller width never truncates the input.
pub fn padHex(allocator: Allocator, text: []const u8, size: u16, dir: Direction) ![]u8 {
    if (!isHex(text)) return error.InvalidHex;
    return pad(allocator, text, size, dir);
}

fn pad(allocator: Allocator, text: []const u8, size: u16, dir: Direction) ![]u8 {
    const digits = text[2..];
    const width = @as(usize, size) * 2;
    if (digits.len > width) return error.SizeOverflow;
    const result = try allocator.alloc(u8, width + 2);
    @memcpy(result[0..2], "0x");
    const body = result[2..];
    switch (dir) {
        .left => {
            const start = width - digits.len;
            @memset(body[0..start], '0');
            @memcpy(body[start..], digits);
        },
        .right => {
            @memcpy(body[0..digits.len], digits);
            @memset(body[digits.len..], '0');
        },
    }
    return result;
}

fn resize(allocator: Allocator, owned: []u8, size: ?u16, dir: Direction) ![]u8 {
    const len = size orelse return owned;
    if (owned.len == 2 + 2 * @as(usize, len)) return owned;
    defer allocator.free(owned);
    return pad(allocator, owned, len, dir);
}

/// Unsized quantities use minimal digits, including "0x0" for zero.
/// For this operation only, viem treats size zero as an omitted width.
pub fn numberToHex(allocator: Allocator, value: u256, size: ?u16) ![]u8 {
    return resize(allocator, try hex.u256ToHex(allocator, value), if (size == 0) null else size, .left);
}

/// Byte strings keep both digits of every byte. Extra zeros go on the right.
pub fn bytesToHex(allocator: Allocator, bytes: []const u8, size: ?u16) ![]u8 {
    return resize(allocator, try hex.bytesToHex(allocator, bytes), size, .right);
}

test {
    _ = @import("tests.zig");
}
