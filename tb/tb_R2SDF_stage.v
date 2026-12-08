`timescale 1ns / 1ps

module tb_R2SDF_stage;

    localparam DATA_W      = 16;
    localparam TWIDDLE_W   = 16;
    localparam DELAY_LEN   = 4;
    localparam BF2_LATENCY = 3;
    localparam CLK_PERIOD  = 10; // 100 MHz
    localparam TOLERANCE   = 2;  // Dopuszczalny blad
    localparam MAX_TESTS   = 64; // Rozmiar bufora kolejki

    reg                         clk;
    reg                         rst_n;
    reg                         valid_in;
    reg  signed [DATA_W-1:0]    x_re_in;
    reg  signed [DATA_W-1:0]    x_im_in;
    reg  signed [TWIDDLE_W-1:0] tw_re;
    reg  signed [TWIDDLE_W-1:0] tw_im;

    wire signed [DATA_W-1:0]    y_re_out;
    wire signed [DATA_W-1:0]    y_im_out;
    wire                        valid_out;

    R2SDF_stage #(
        .DATA_W(DATA_W),
        .TWIDDLE_W(TWIDDLE_W),
        .DELAY_LEN(DELAY_LEN),
        .BF2_LATENCY(BF2_LATENCY)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .valid_in(valid_in),
        .x_re_in(x_re_in),
        .x_im_in(x_im_in),
        .tw_re(tw_re),
        .tw_im(tw_im),
        .y_re_out(y_re_out),
        .y_im_out(y_im_out),
        .valid_out(valid_out)
    );

    initial clk = 1'b0;
    always #(CLK_PERIOD/2) clk = ~clk;

    // -------------------------------------------------------------------------
    // Scoreboard (kolejka FIFO na wartosci oczekiwane)
    // -------------------------------------------------------------------------
    reg signed [DATA_W-1:0] exp_re_mem   [0:MAX_TESTS-1];
    reg signed [DATA_W-1:0] exp_im_mem   [0:MAX_TESTS-1];
    reg [8*24-1:0]          test_tag_mem [0:MAX_TESTS-1];

    integer wr_ptr   = 0;
    integer rd_ptr   = 0;
    integer pass_cnt = 0;
    integer fail_cnt = 0;

    function integer abs_val;
        input integer val;
        begin
            abs_val = (val < 0) ? -val : val;
        end
    endfunction

    task push_expected;
        input signed [DATA_W-1:0] e_re;
        input signed [DATA_W-1:0] e_im;
        input [8*24-1:0]          tag;
        begin
            exp_re_mem[wr_ptr]   = e_re;
            exp_im_mem[wr_ptr]   = e_im;
            test_tag_mem[wr_ptr] = tag;
            wr_ptr = wr_ptr + 1;
        end
    endtask

    // Wysyla pojedyncza probke na wejscie i wstawia opcjonalna przerwe
    task send_sample;
        input signed [DATA_W-1:0] re_val;
        input signed [DATA_W-1:0] im_val;
        input integer             idle_after;
        begin
            @(posedge clk);
            valid_in <= 1'b1;
            x_re_in  <= re_val;
            x_im_in  <= im_val;

            if (idle_after > 0) begin
                repeat (idle_after) begin
                    @(posedge clk);
                    valid_in <= 1'b0;
                    x_re_in  <= 16'sd0;
                    x_im_in  <= 16'sd0;
                end
            end
        end
    endtask

    // Reset ukladu miedzy kolejnymi scenariuszami testowymi
    task reset_dut;
        begin
            @(posedge clk);
            valid_in <= 1'b0;
            x_re_in  <= 16'sd0;
            x_im_in  <= 16'sd0;
            @(negedge clk);
            rst_n = 1'b0;
            repeat (3) @(posedge clk);
            @(negedge clk);
            rst_n = 1'b1;
            @(posedge clk);
        end
    endtask

    // -------------------------------------------------------------------------
    // Sekwencja testowa (4 scenariusze: ciagly, obrot -j, przerwy, edge cases)
    // -------------------------------------------------------------------------
    initial begin
        $dumpfile("tb/tb_R2SDF_stage.vcd");
        $dumpvars(0, tb_R2SDF_stage);

        // Stan poczatkowy i reset
        rst_n    = 1'b0;
        valid_in = 1'b0;
        x_re_in  = 16'sd0;
        x_im_in  = 16'sd0;
        tw_re    = 16'sd32767; // W = 1 + 0j
        tw_im    = 16'sd0;

        repeat (4) @(posedge clk);
        rst_n = 1'b1;
        @(posedge clk);

        // =====================================================================
        // TEST 1: Ciagly strumien danych, W = 1 + 0j
        // =====================================================================
        tw_re <= 16'sd32767;
        tw_im <= 16'sd0;

        // Faza A (ladowanie FIFO: x0 = 1, 2, 3, 4)
        send_sample(16'sd1, 16'sd0, 0);
        send_sample(16'sd2, 16'sd0, 0);
        send_sample(16'sd3, 16'sd0, 0);
        send_sample(16'sd4, 16'sd0, 0);

        // Faza B (x1 = 10, 20, 30, 40 -> wyjscie y0 = (x0 + x1)/2)
        send_sample(16'sd10, 16'sd0, 0); push_expected(16'sd5,  16'sd0, "T1_y0_1_10");
        send_sample(16'sd20, 16'sd0, 0); push_expected(16'sd11, 16'sd0, "T1_y0_2_20");
        send_sample(16'sd30, 16'sd0, 0); push_expected(16'sd16, 16'sd0, "T1_y0_3_30");
        send_sample(16'sd40, 16'sd0, 0); push_expected(16'sd22, 16'sd0, "T1_y0_4_40");

        // Kolejna Faza A (wypycha zmagazynowane y1 = ((x0 - x1)/2)*1)
        send_sample(16'sd100, 16'sd0, 0); push_expected(-16'sd5,  16'sd0, "T1_y1_1_10");
        send_sample(16'sd100, 16'sd0, 0); push_expected(-16'sd9,  16'sd0, "T1_y1_2_20");
        send_sample(16'sd100, 16'sd0, 0); push_expected(-16'sd14, 16'sd0, "T1_y1_3_30");
        send_sample(16'sd100, 16'sd0, 0); push_expected(-16'sd18, 16'sd0, "T1_y1_4_40");

        @(posedge clk);
        valid_in <= 1'b0;
        repeat (8) @(posedge clk);
        reset_dut();

        // =====================================================================
        // TEST 2: Mnozenie zespolone przez twiddle W = 0 - 1j (-90 st)
        // =====================================================================
        tw_re <= 16'sd0;
        tw_im <= -16'sd32768;

        // Faza A (x0 = 10, 20, 30, 40)
        send_sample(16'sd10, 16'sd0, 0);
        send_sample(16'sd20, 16'sd0, 0);
        send_sample(16'sd30, 16'sd0, 0);
        send_sample(16'sd40, 16'sd0, 0);

        // Faza B (x1 = 2, 4, 6, 8 -> y0 rzeczywiste)
        send_sample(16'sd2, 16'sd0, 0); push_expected(16'sd6,  16'sd0, "T2_y0_10_2");
        send_sample(16'sd4, 16'sd0, 0); push_expected(16'sd12, 16'sd0, "T2_y0_20_4");
        send_sample(16'sd6, 16'sd0, 0); push_expected(16'sd18, 16'sd0, "T2_y0_30_6");
        send_sample(16'sd8, 16'sd0, 0); push_expected(16'sd24, 16'sd0, "T2_y0_40_8");

        // Kolejna Faza A (wypycha y1 obrocone o -90 st -> ujemna czesc urojona)
        send_sample(16'sd0, 16'sd0, 0); push_expected(16'sd0, -16'sd4,  "T2_y1_rot_0");
        send_sample(16'sd0, 16'sd0, 0); push_expected(16'sd0, -16'sd8,  "T2_y1_rot_1");
        send_sample(16'sd0, 16'sd0, 0); push_expected(16'sd0, -16'sd12, "T2_y1_rot_2");
        send_sample(16'sd0, 16'sd0, 0); push_expected(16'sd0, -16'sd16, "T2_y1_rot_3");

        @(posedge clk);
        valid_in <= 1'b0;
        repeat (8) @(posedge clk);
        reset_dut();

        // =====================================================================
        // TEST 3: Strumien z przerwami w valid_in (bubbles / stalls), W = 1 + 0j
        // =====================================================================
        tw_re <= 16'sd32767;
        tw_im <= 16'sd0;

        // Faza A z przerwami 1..2 takty
        send_sample(16'sd10, 16'sd0, 1);
        send_sample(16'sd20, 16'sd0, 2);
        send_sample(16'sd30, 16'sd0, 1);
        send_sample(16'sd40, 16'sd0, 2);

        // Faza B z przerwami 1..3 takty
        send_sample(16'sd2, 16'sd0, 1); push_expected(16'sd6,  16'sd0, "T3_gap_y0_10_2");
        send_sample(16'sd4, 16'sd0, 1); push_expected(16'sd12, 16'sd0, "T3_gap_y0_20_4");
        send_sample(16'sd6, 16'sd0, 3); push_expected(16'sd18, 16'sd0, "T3_gap_y0_30_6");
        send_sample(16'sd8, 16'sd0, 0); push_expected(16'sd24, 16'sd0, "T3_gap_y0_40_8");

        @(posedge clk);
        valid_in <= 1'b0;
        repeat (8) @(posedge clk);
        reset_dut();

        // =====================================================================
        // TEST 4: Edge cases (wartosci skrajne U2: +32767, -32768 oraz W = -1)
        // =====================================================================
        tw_re <= -16'sd32768; // W = -1 + 0j
        tw_im <= 16'sd0;

        // Faza A: maksima dodatnie i ujemne
        send_sample(16'sd32767,   16'sd32767,  0);
        send_sample(-16'sd32768, -16'sd32768, 0);
        send_sample(-16'sd32768,  16'sd32767, 0);
        send_sample(16'sd32767,  -16'sd32768, 0);

        // Faza B: pary dajace zarowno maksymalna sume jak i maksymalna roznice
        send_sample(16'sd32767,   16'sd32767,  0); push_expected(16'sd32767,   16'sd32767,  "T4_max_pos");
        send_sample(-16'sd32768, -16'sd32768, 0); push_expected(-16'sd32768, -16'sd32768, "T4_min_neg");
        send_sample(16'sd32767,  -16'sd32768, 0); push_expected(16'sd0,       16'sd0,      "T4_max_diff_y0");
        send_sample(-16'sd32768,  16'sd32767, 0); push_expected(16'sd0,       16'sd0,      "T4_min_diff_y0");

        // Wypychanie y1 dla edge cases (mnozonych przez W = -1)
        send_sample(16'sd0, 16'sd0, 0); push_expected(16'sd0,       16'sd0,      "T4_y1_zero_0");
        send_sample(16'sd0, 16'sd0, 0); push_expected(16'sd0,       16'sd0,      "T4_y1_zero_1");
        send_sample(16'sd0, 16'sd0, 0); push_expected(16'sd32767,  -16'sd32768, "T4_y1_extreme_2");
        send_sample(16'sd0, 16'sd0, 0); push_expected(-16'sd32768,  16'sd32767, "T4_y1_extreme_3");

        @(posedge clk);
        valid_in <= 1'b0;
        repeat (12) @(posedge clk);

        // ---------------------------------------------------------------------
        // Podsumowanie symulacji
        // ---------------------------------------------------------------------
        $display("\n======================================================================");
        $display(" PODSUMOWANIE SYMULACJI R2SDF_stage (Tolerancja = +/- %0d LSB)", TOLERANCE);
        $display(" Oczekiwano     : %0d | Odebrano : %0d", wr_ptr, rd_ptr);
        $display(" PASS           : %0d", pass_cnt);
        $display(" FAIL           : %0d", fail_cnt);
        if (fail_cnt == 0 && wr_ptr == rd_ptr)
            $display(" STATUS         : ALL TESTS PASSED!");
        else
            $display(" STATUS         : SIMULATION FAILED!");
        $display("======================================================================\n");

        $finish;
    end

    // -------------------------------------------------------------------------
    // Monitor wyjscia i automatyczne sprawdzanie
    // -------------------------------------------------------------------------
    integer diff_re, diff_im;
    reg     test_ok;

    always @(posedge clk) begin
        #1;
        if (rst_n && valid_out) begin
            if (rd_ptr >= wr_ptr) begin
                $display("[ERROR] t=%0t ns | Odebrano nadmiarowe valid_out! y = %0d + j*(%0d)",
                         $time, y_re_out, y_im_out);
                fail_cnt = fail_cnt + 1;
            end else if ((y_re_out === {DATA_W{1'bx}}) || (y_im_out === {DATA_W{1'bx}})) begin
                fail_cnt = fail_cnt + 1;
                $display("[FAIL] #%0d (%0s) | t=%0t ns | Wartosc X na wyjsciu!",
                         rd_ptr + 1, test_tag_mem[rd_ptr], $time);
                rd_ptr = rd_ptr + 1;
            end else begin
                diff_re = y_re_out - exp_re_mem[rd_ptr];
                diff_im = y_im_out - exp_im_mem[rd_ptr];

                test_ok = (abs_val(diff_re) <= TOLERANCE) &&
                          (abs_val(diff_im) <= TOLERANCE);

                if (test_ok) begin
                    pass_cnt = pass_cnt + 1;
                    $display("[PASS] #%0d (%0s) (t=%0t ns) | y = %0d + j*(%0d) [err: %0d, %0d]",
                             rd_ptr + 1, test_tag_mem[rd_ptr], $time,
                             y_re_out, y_im_out, diff_re, diff_im);
                end else begin
                    fail_cnt = fail_cnt + 1;
                    $display("[FAIL] #%0d (%0s) (t=%0t ns):",
                             rd_ptr + 1, test_tag_mem[rd_ptr], $time);
                    $display("       otrzymano  = %0d + j*(%0d)", y_re_out, y_im_out);
                    $display("       oczekiwano = %0d + j*(%0d) [err: %0d, %0d]",
                             exp_re_mem[rd_ptr], exp_im_mem[rd_ptr], diff_re, diff_im);
                end

                rd_ptr = rd_ptr + 1;
            end
        end
    end

endmodule