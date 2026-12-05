`timescale 1ns / 1ps

// char_rom_8x16
// 8x16 character ROM for hex digits 0..F.
//
// Interface summary:
// - Inputs select a character (char_index) and a row within that character (row).
// - Output pixel_row is the 8-pixel pattern for that row.
//   bit[7] is the leftmost pixel, bit[0] is the rightmost pixel.
//
// Storage map:
// - 16 characters × 16 rows = 256 bytes total
// - Address = {char_index[3:0], row[3:0]}

module char_rom_8x16 (
    // Clock for registered ROM output
    input  wire       clk,

    // Character selector: 0..15 corresponds to '0'..'F'
    input  wire [3:0] char_index,

    // Row within the character cell: 0..15 (top to bottom)
    input  wire [3:0] row,

    // Registered output row: 8 pixels, bit 7 is leftmost
    output reg  [7:0] pixel_row
);

    // ------------------------------------------------------------------------
    // ROM storage (256 entries)
    // ------------------------------------------------------------------------
    // Each entry is one 8-bit row of pixels.
    // The file "char_rom_8x16.mem" is expected to contain 256 hex bytes.
    reg [7:0] rom [0:255];

    // ------------------------------------------------------------------------
    // ROM initialization
    // ------------------------------------------------------------------------
    // Load font data at time 0 in simulation (and for FPGA flows that infer ROM init).
    initial begin
        $readmemh("char_rom_8x16.mem", rom);
    end

    // ------------------------------------------------------------------------
    // Registered ROM read
    // ------------------------------------------------------------------------
    // On each clk, output the selected row of the selected character.
    // (Registered output keeps timing predictable for the renderer pipeline.)
    always @(posedge clk) begin
        pixel_row <= rom[{char_index, row}];
    end

endmodule