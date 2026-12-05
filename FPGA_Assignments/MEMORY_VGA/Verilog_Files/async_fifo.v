`timescale 1ns / 1ps

//------------------------------------------------------------------------------
// async_fifo.v
//
// Purpose:
//   Dual-clock (asynchronous) FIFO with Gray-coded pointer synchronization.
//   Write side and read side live in different clock domains.
//
// Interface summary:
//   - Write domain (wr_clk):
//       wr_en + wr_data push into FIFO when not full
//       wr_full indicates FIFO cannot accept more data
//   - Read domain (rd_clk):
//       rd_en pops from FIFO when not empty
//       rd_data presents the word at the current read pointer
//       rd_empty indicates FIFO has no valid data to read
//
// Algorithm (how full/empty works):
//   - Maintain binary pointers for addressing the RAM.
//   - Convert binary pointers to Gray code before crossing clock domains.
//   - Synchronize Gray pointers with 2 flops in the receiving domain.
//   - EMPTY (read side): next read Gray pointer equals synchronized write Gray.
//   - FULL  (write side): next write Gray pointer equals synchronized read Gray
//     with the top two bits inverted.
//
// Quick example (conceptual):
//   If write pointer is about to "lap" the read pointer by exactly DEPTH entries,
//   the Gray-code comparison matches the read Gray pointer with MSBs inverted,
//   and wr_full asserts to prevent overwriting unread data.
//------------------------------------------------------------------------------

module async_fifo #(
    parameter DATA_WIDTH = 64,
    parameter ADDR_WIDTH = 4    // FIFO depth = 2^ADDR_WIDTH
)(
    //--------------------------------------------------------------------------
    // Write side (wr_clk domain)
    //--------------------------------------------------------------------------
    input  wire                    wr_clk,
    input  wire                    wr_rst,     // active-high reset (wr_clk domain)
    input  wire [DATA_WIDTH-1:0]   wr_data,
    input  wire                    wr_en,
    output wire                    wr_full,

    //--------------------------------------------------------------------------
    // Read side (rd_clk domain)
    //--------------------------------------------------------------------------
    input  wire                    rd_clk,
    input  wire                    rd_rst,     // active-high reset (rd_clk domain)
    output wire [DATA_WIDTH-1:0]   rd_data,
    input  wire                    rd_en,
    output wire                    rd_empty
);

    localparam DEPTH = 1 << ADDR_WIDTH;

    //--------------------------------------------------------------------------
    // Dual-port memory (simple reg array)
    //
    // Write: synchronous to wr_clk when wr_advance is true
    // Read : asynchronous (combinational) from current rd_ptr_bin address
    //--------------------------------------------------------------------------
    reg [DATA_WIDTH-1:0] mem [0:DEPTH-1];

    //--------------------------------------------------------------------------
    // Cross-domain pointer synchronizers (Gray code)
    //
    // - rd_ptr_gray is synchronized into wr_clk domain (rd_gray_sync*)
    // - wr_ptr_gray is synchronized into rd_clk domain (wr_gray_sync*)
    //--------------------------------------------------------------------------
    (* ASYNC_REG = "TRUE" *) reg [ADDR_WIDTH:0] rd_gray_sync1, rd_gray_sync2;
    (* ASYNC_REG = "TRUE" *) reg [ADDR_WIDTH:0] wr_gray_sync1, wr_gray_sync2;

    //--------------------------------------------------------------------------
    // WRITE DOMAIN REGISTERS (wr_clk)
    //--------------------------------------------------------------------------
    reg [ADDR_WIDTH:0] wr_ptr_bin;
    reg [ADDR_WIDTH:0] wr_ptr_gray;
    reg                wr_full_ff;

    assign wr_full = wr_full_ff;

    //--------------------------------------------------------------------------
    // READ DOMAIN REGISTERS (rd_clk)
    //--------------------------------------------------------------------------
    reg [ADDR_WIDTH:0] rd_ptr_bin;
    reg [ADDR_WIDTH:0] rd_ptr_gray;
    reg                rd_empty_ff;

    assign rd_empty = rd_empty_ff;

    //--------------------------------------------------------------------------
    // Advance enables
    //
    // wr_advance:
    //   1 when a write is requested and FIFO is not full.
    //
    // rd_advance:
    //   1 when a read is requested and FIFO is not empty.
    //--------------------------------------------------------------------------
    wire wr_advance = wr_en & ~wr_full_ff;
    wire rd_advance = rd_en & ~rd_empty_ff;

    //--------------------------------------------------------------------------
    // Next-pointer math (combinational)
    //
    // Binary increments by 1 when advancing; Gray is computed from next binary:
    //   gray = (bin >> 1) ^ bin
    //--------------------------------------------------------------------------
    wire [ADDR_WIDTH:0] wr_ptr_bin_next  = wr_ptr_bin + wr_advance;
    wire [ADDR_WIDTH:0] wr_ptr_gray_next = (wr_ptr_bin_next >> 1) ^ wr_ptr_bin_next;

    wire [ADDR_WIDTH:0] rd_ptr_bin_next  = rd_ptr_bin + rd_advance;
    wire [ADDR_WIDTH:0] rd_ptr_gray_next = (rd_ptr_bin_next >> 1) ^ rd_ptr_bin_next;

    //--------------------------------------------------------------------------
    // FULL detection (wr_clk domain)
    //
    // Full when next write Gray equals synchronized read Gray with the two MSBs
    // inverted (classic async FIFO full test).
    //--------------------------------------------------------------------------
    wire wr_full_next =
        (wr_ptr_gray_next ==
            {~rd_gray_sync2[ADDR_WIDTH:ADDR_WIDTH-1],
              rd_gray_sync2[ADDR_WIDTH-2:0]});

    //--------------------------------------------------------------------------
    // EMPTY detection (rd_clk domain)
    //
    // Empty when next read Gray equals synchronized write Gray.
    //--------------------------------------------------------------------------
    wire rd_empty_next = (rd_ptr_gray_next == wr_gray_sync2);

    //--------------------------------------------------------------------------
    // READ DATA (asynchronous read style)
    //
    // rd_data reflects the location addressed by the current read pointer.
    // A consumer should only treat rd_data as valid when rd_empty=0.
    //--------------------------------------------------------------------------
    assign rd_data = mem[rd_ptr_bin[ADDR_WIDTH-1:0]];

    //--------------------------------------------------------------------------
    // MEMORY WRITE (wr_clk domain)
    //
    // Write occurs only when wr_advance is true.
    // Explicit else is included so the "no write" path is obvious.
    //--------------------------------------------------------------------------
    always @(posedge wr_clk) begin
        if (wr_advance) begin
            mem[wr_ptr_bin[ADDR_WIDTH-1:0]] <= wr_data;
        end else begin
            // No write this cycle
            mem[wr_ptr_bin[ADDR_WIDTH-1:0]] <= mem[wr_ptr_bin[ADDR_WIDTH-1:0]];
        end
    end

    //--------------------------------------------------------------------------
    // WRITE POINTER + FULL FLAG UPDATE (wr_clk domain)
    //--------------------------------------------------------------------------
    always @(posedge wr_clk) begin
        if (wr_rst) begin
            wr_ptr_bin  <= { (ADDR_WIDTH+1){1'b0} };
            wr_ptr_gray <= { (ADDR_WIDTH+1){1'b0} };
            wr_full_ff  <= 1'b0;
        end else begin
            // Advance pointers when allowed; otherwise hold prior values
            wr_ptr_bin  <= wr_ptr_bin_next;
            wr_ptr_gray <= wr_ptr_gray_next;
            wr_full_ff  <= wr_full_next;
        end
    end

    //--------------------------------------------------------------------------
    // SYNC READ GRAY POINTER INTO WRITE CLOCK DOMAIN
    //--------------------------------------------------------------------------
    always @(posedge wr_clk) begin
        if (wr_rst) begin
            rd_gray_sync1 <= { (ADDR_WIDTH+1){1'b0} };
            rd_gray_sync2 <= { (ADDR_WIDTH+1){1'b0} };
        end else begin
            rd_gray_sync1 <= rd_ptr_gray;
            rd_gray_sync2 <= rd_gray_sync1;
        end
    end

    //--------------------------------------------------------------------------
    // READ POINTER + EMPTY FLAG UPDATE (rd_clk domain)
    //--------------------------------------------------------------------------
    always @(posedge rd_clk) begin
        if (rd_rst) begin
            rd_ptr_bin  <= { (ADDR_WIDTH+1){1'b0} };
            rd_ptr_gray <= { (ADDR_WIDTH+1){1'b0} };
            rd_empty_ff <= 1'b1;
        end else begin
            // Advance pointers when allowed; otherwise hold prior values
            rd_ptr_bin  <= rd_ptr_bin_next;
            rd_ptr_gray <= rd_ptr_gray_next;
            rd_empty_ff <= rd_empty_next;
        end
    end

    //--------------------------------------------------------------------------
    // SYNC WRITE GRAY POINTER INTO READ CLOCK DOMAIN
    //--------------------------------------------------------------------------
    always @(posedge rd_clk) begin
        if (rd_rst) begin
            wr_gray_sync1 <= { (ADDR_WIDTH+1){1'b0} };
            wr_gray_sync2 <= { (ADDR_WIDTH+1){1'b0} };
        end else begin
            wr_gray_sync1 <= wr_ptr_gray;
            wr_gray_sync2 <= wr_gray_sync1;
        end
    end

endmodule