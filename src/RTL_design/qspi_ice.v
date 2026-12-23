module qspi_ice #(parameter CMD_DEPTH=16, TX_DEPTH=16)
(
    input wire clk,
    input wire rst_n,

    //APB Config Registers
    input wire start,

    input wire is_read,
    input wire is_write,
    input wire erase_en,

    input wire opcode_en,
    input wire addr_en,
    input wire mode_en,
    input wire dummy_en,
    input wire data_en,

    input wire [1:0] addr_mode,
    input wire [1:0] mode_mode,
    input wire [1:0] dummy_mode,
    input wire [1:0] data_mode,

    input wire [7:0]  opcode,
    input wire [23:0] address,
    input wire [7:0]  mode_byte,
    input wire [7:0]  dummy_cycles,
    input wire [15:0] data_len,
    //TX fifo
    input  wire        tx_push,
    //CMD FIFO
    input  wire        cmd_fifo_full,
    output wire        cmd_fifo_wr_en,
    output wire [79:0] cmd_fifo_wdata,

    //QSPI Status
    input wire qspi_done,

    //RX FIFO
    input wire [31:0] rx_fifo_rdata,
    input wire        rx_fifo_empty,
    output wire       rx_fifo_rd_en,

    //Back To APB
    output reg [31:0] ice_rdata,
    output wire       busy,
    output reg        done,
    output reg        error
);

// Descriptor Packing
wire [79:0] txn_desc;

assign txn_desc =
{
    is_read,
    is_write,
    erase_en,

    opcode_en,
    addr_en,
    mode_en,
    dummy_en,
    data_en,

    addr_mode,
    mode_mode,
    dummy_mode,
    data_mode,

    opcode,
    address,
    mode_byte,
    dummy_cycles,
    data_len
};


// CTRL is registered before START is observed here. Enqueue this descriptor
// on the very same PCLK edge used for the admission decision.
localparam CW = $clog2(CMD_DEPTH + 3);
localparam TW = $clog2(TX_DEPTH + 1);
reg [CW-1:0] outstanding;
reg [TW-1:0] unreserved_words;
reg rx_pending;
wire payload = data_en && (data_len != 0);
wire needs_tx = is_write && payload;
wire bad_type = (is_read && is_write) || (erase_en && (is_read || is_write));
wire bad_len = data_en && ((is_read && data_len > 16'd4) ||
                           (is_write && data_len > 16'd32));
wire invalid = !opcode_en || bad_type || bad_len ||
               (needs_tx && unreserved_words == 0);

assign cmd_fifo_wr_en = start && !cmd_fifo_full && !invalid;
assign cmd_fifo_wdata = txn_desc;
assign busy = (outstanding != 0);

// For a read the FIFO word itself is the completion token. For all other
// operations qspi_done is a single synchronized completion pulse.
assign rx_fifo_rd_en = !rx_fifo_empty && !rx_pending;
wire retire = qspi_done || rx_pending;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        outstanding      <= 0;
        unreserved_words <= 0;
        rx_pending       <= 1'b0;
        ice_rdata        <= 0;
        done             <= 1'b0;
        error            <= 1'b0;
    end else begin
        if (start) error <= cmd_fifo_full || invalid;

        // Reserve a TX word at acceptance, not at the later SPI-domain pop.
        case ({tx_push,cmd_fifo_wr_en && needs_tx})
            2'b10: unreserved_words <= unreserved_words + 1'b1;
            2'b01: unreserved_words <= unreserved_words - 1'b1;
            default: unreserved_words <= unreserved_words;
        endcase
        case ({cmd_fifo_wr_en,retire})
            2'b10: outstanding <= outstanding + 1'b1;
            2'b01: outstanding <= outstanding - 1'b1;
            default: outstanding <= outstanding;
        endcase

        // fifo_mem has a registered read port. Capture one edge after pop.
        rx_pending <= rx_fifo_rd_en;
        if (rx_pending) ice_rdata <= rx_fifo_rdata;
        done <= retire;
    end
end
endmodule
