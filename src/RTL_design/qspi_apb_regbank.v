
module qspi_apb_regbank
(
    input  wire         PCLK,
    input  wire         PRESETn,
    input  wire         PSEL,
    input  wire         PENABLE,
    input  wire         PWRITE,
    input  wire [7:0]   PADDR,
    input  wire [31:0]  PWDATA,
    output wire         PREADY,
    output reg  [31:0]  PRDATA,
    output reg          PERROR,

    // TX FIFO
    output reg          tx_fifo_wr_en,
    output reg  [31:0]  tx_fifo_wdata,
    input  wire         tx_fifo_full,
    input  wire         cmd_fifo_full,

    // ICE Interface
    output reg          start,
    output reg          is_read,
    output reg          is_write,
    output reg          erase_en,
    output reg          opcode_en,
    output reg          addr_en,
    output reg          mode_en,
    output reg          dummy_en,
    output reg          data_en,
    output reg  [1:0]   addr_mode,
    output reg  [1:0]   mode_mode,
    output reg  [1:0]   dummy_mode,
    output reg  [1:0]   data_mode,
    output reg  [7:0]   opcode,
    output reg  [23:0]  address,
    output reg  [7:0]   mode_byte,
    output reg  [7:0]   dummy_cycles,
    output reg  [15:0]  data_len,

    // From ICE
    input  wire [31:0]  ice_rdata,
    input  wire         busy,
    input  wire         done,
    input  wire         error
);

// REGISTER ADDRESS MAP
localparam CTRL_REG      = 8'h00;
localparam OPCODE_REG    = 8'h04;
localparam ADDR_REG      = 8'h08;
localparam MODEBYTE_REG  = 8'h0C;
localparam DUMMY_REG     = 8'h10;
localparam DATALEN_REG   = 8'h14;
localparam MODECFG_REG   = 8'h18;
localparam TXDATA_REG    = 8'h1C;
localparam RXDATA_REG    = 8'h20;
localparam STATUS_REG    = 8'h24;

// APB CONTROL SIGNALS
wire apb_write;
wire apb_read;
wire tx_access;

assign tx_access = (PSEL && PENABLE && PWRITE &&
                    (PADDR == TXDATA_REG));

// PREADY: Wait when TX FIFO or command FIFO is full
assign PREADY = tx_access ?
                (!tx_fifo_full && !cmd_fifo_full) : 1'b1;

// APB access qualification
assign apb_write = PSEL && PENABLE && PREADY && PWRITE;
assign apb_read  = PSEL && PENABLE && PREADY && !PWRITE;


// WRITE LOGIC
always @(posedge PCLK or negedge PRESETn)
begin
    if (!PRESETn)
    begin
        start          <= 1'b0;
        is_read        <= 1'b0;
        is_write       <= 1'b0;
        erase_en       <= 1'b0;
        opcode_en      <= 1'b0;
        addr_en        <= 1'b0;
        mode_en        <= 1'b0;
        dummy_en       <= 1'b0;
        data_en        <= 1'b0;
        opcode         <= 8'd0;
        address        <= 24'd0;
        mode_byte      <= 8'd0;
        dummy_cycles   <= 8'd0;
        data_len       <= 16'd0;
        addr_mode      <= 2'd0;
        mode_mode      <= 2'd0;
        dummy_mode     <= 2'd0;
        data_mode      <= 2'd0;
        tx_fifo_wr_en  <= 1'b0;
        tx_fifo_wdata  <= 32'd0;
    end
    else
    begin
        // Default pulse signals
        start         <= 1'b0;
        tx_fifo_wr_en <= 1'b0;
        if (apb_write)
        begin
            case (PADDR)

                CTRL_REG:
                begin
                    start    <= PWDATA[0];
                    is_read  <= PWDATA[1];
                    is_write <= PWDATA[2];
                    erase_en <= PWDATA[3];
                end

                OPCODE_REG:
                begin
                    opcode_en <= PWDATA[8];
                    opcode    <= PWDATA[7:0];
                end

                ADDR_REG:
                begin
                    addr_en <= PWDATA[24];
                    address <= PWDATA[23:0];
                end

                MODEBYTE_REG:
                begin
                    mode_en   <= PWDATA[8];
                    mode_byte <= PWDATA[7:0];
                end

                DUMMY_REG:
                begin
                    dummy_en     <= PWDATA[8];
                    dummy_cycles <= PWDATA[7:0];
                end

                DATALEN_REG:
                begin
                    data_en  <= PWDATA[16];
                    data_len <= PWDATA[15:0];
                end

                MODECFG_REG:
                begin
                    addr_mode  <= PWDATA[1:0];
                    mode_mode  <= PWDATA[3:2];
                    dummy_mode <= PWDATA[5:4];
                    data_mode  <= PWDATA[7:6];
                end

                TXDATA_REG:
                begin
                    if (!tx_fifo_full && !cmd_fifo_full)
                    begin
                        tx_fifo_wr_en <= 1'b1;
                        tx_fifo_wdata <= PWDATA;
                    end
                end

                default:
                begin
                    // Invalid write address.
                end

            endcase
        end
    end
end


// READ DATA AND PERROR LOGIC


always @(*)
begin
    PRDATA = 32'd0;
    PERROR = 1'b0;

    if (PSEL && PENABLE)
    begin
        if (!PWRITE)
        begin
            case (PADDR)

                CTRL_REG:
                begin
                    PRDATA = {
                        28'd0,
                        erase_en,
                        is_write,
                        is_read,
                        start
                    };
                end

                OPCODE_REG:
                begin
                    PRDATA = {
                        23'd0,
                        opcode_en,
                        opcode
                    };
                end

                ADDR_REG:
                begin
                    PRDATA = {
                        7'd0,
                        addr_en,
                        address
                    };
                end

                MODEBYTE_REG:
                begin
                    PRDATA = {
                        23'd0,
                        mode_en,
                        mode_byte
                    };
                end

                DUMMY_REG:
                begin
                    PRDATA = {
                        23'd0,
                        dummy_en,
                        dummy_cycles
                    };
                end

                DATALEN_REG:
                begin
                    PRDATA = {
                        15'd0,
                        data_en,
                        data_len
                    };
                end

                MODECFG_REG:
                begin
                    PRDATA = {
                        24'd0,
                        data_mode,
                        dummy_mode,
                        mode_mode,
                        addr_mode
                    };
                end

                RXDATA_REG:
                begin
                    PRDATA = ice_rdata;
                end

                STATUS_REG:
                begin
                    PRDATA = {
                        29'd0,
                        error,
                        done,
                        busy
                    };
                end

                default:
                begin
                    PRDATA = 32'd0;
                    PERROR = 1'b1;
                end

            endcase
        end
        else
        begin
            // Read-only registers cannot be written.
            case (PADDR)

                RXDATA_REG,
                STATUS_REG:
                begin
                    PERROR = 1'b1;
                end

                CTRL_REG,
                OPCODE_REG,
                ADDR_REG,
                MODEBYTE_REG,
                DUMMY_REG,
                DATALEN_REG,
                MODECFG_REG,
                TXDATA_REG:
                begin
                    PERROR = 1'b0;
                end

                default:
                begin
                    PERROR = 1'b1;
                end

            endcase
        end
    end
end

endmodule
