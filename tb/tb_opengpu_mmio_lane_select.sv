module tb_opengpu_mmio_lane_select;
    parameter integer LANES = 8;
    logic clk = 1'b0, rst_n = 1'b0;
    logic req_valid = 1'b0, req_ready, req_write = 1'b0;
    logic [7:0] req_addr = '0;
    logic [31:0] req_wdata = '0;
    logic rsp_valid, rsp_ready = 1'b0, rsp_error;
    logic [31:0] rsp_rdata;
    localparam logic [7:0] REG_SELECT = 8'h18, MEM_SELECT = 8'h44;

    always #5 clk = !clk;
    opengpu_mmio #(.LANES(LANES)) dut (.*);

    task automatic access(input bit write_req, input logic [7:0] addr,
                          input logic [31:0] data, input bit expected_error);
        @(negedge clk);
        if (!req_ready)
            $fatal(1, "LANES=%0d unexpected request stall", LANES);
        req_valid = 1;
        req_write = write_req;
        req_addr = addr;
        req_wdata = write_req ? data : '0;
        @(negedge clk);
        req_valid = 0;
        repeat (2) begin
            if (!rsp_valid || (rsp_error !== expected_error))
                $fatal(1, "LANES=%0d MMIO %h lane=%0d got error=%b expected=%b",
                       LANES, addr, data[3:0], rsp_error, expected_error);
            if (!write_req && rsp_rdata !== data)
                $fatal(1, "LANES=%0d MMIO %h got=%h expected=%h", LANES, addr, rsp_rdata, data);
            @(negedge clk);
        end
        rsp_ready = 1;
        @(negedge clk);
        rsp_ready = 0;
    endtask

    initial begin
        repeat (2) @(negedge clk);
        rst_n = 1;
        for (integer lane = 0; lane < LANES; lane++) begin
            access(1, REG_SELECT, 32'hA0 | lane, 0);
            access(0, REG_SELECT, 32'hA0 | lane, 0);
            access(1, MEM_SELECT, 32'h2300 | lane, 0);
            access(0, MEM_SELECT, 32'h2300 | lane, 0);
        end

        // In-range selection must survive each rejected write, including
        // lane codes that can alias after narrowing to LANE_W.
        for (integer lane = LANES; lane < 16; lane++) begin
            if (!$test$plusargs("mem_only")) begin
                access(1, REG_SELECT, 32'hB0 | lane, 1);
                access(0, REG_SELECT, 32'hA0 | (LANES-1), 0);
            end
            access(1, MEM_SELECT, 32'h1200 | lane, 1);
            access(0, MEM_SELECT, 32'h2300 | (LANES-1), 0);
        end

        $display("PASS LANES=%0d both selectors: legal=%0d rejected=%0d", LANES, LANES, 16-LANES);
        $finish;
    end
endmodule
