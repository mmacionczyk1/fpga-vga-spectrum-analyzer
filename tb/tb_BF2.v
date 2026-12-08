`timescale 1ns / 1ps

module tb_BF2;

    localparam DATA_W     = 16;
    localparam TWIDDLE_W  = 16;
    localparam CLK_PERIOD = 10; // 100 MHz
    localparam TOLERANCE  = 2;  // Dopuszczalny blad (np. wynikajacy z obcinania LSB / Q1.15)
    localparam MAX_TESTS  = 64; // Rozmiar bufora kolejki

    reg                         clk;
    reg                         rst_n;
    reg                         valid_in;
    reg  signed [DATA_W-1:0]    x0_re, x0_im;
    reg  signed [DATA_W-1:0]    x1_re, x1_im;
    reg  signed [TWIDDLE_W-1:0] tw_re, tw_im;

    wire signed [DATA_W-1:0]    y0_re, y0_im;
    wire signed [DATA_W-1:0]    y1_re, y1_im;
    wire                        valid_out;

    BF2 #(
        .DATA_W(DATA_W),
        .TWIDDLE_W(TWIDDLE_W)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .valid_in(valid_in),
        .x0_re(x0_re),
        .x0_im(x0_im),
        .x1_re(x1_re),
        .x1_im(x1_im),
        .tw_re(tw_re),
        .tw_im(tw_im),
        .y0_re(y0_re),
        .y0_im(y0_im),
        .y1_re(y1_re),
        .y1_im(y1_im),
        .valid_out(valid_out)
    );

    initial clk = 1'b0;
    always #(CLK_PERIOD/2) clk = ~clk;

    // -------------------------------------------------------------------------
    // kolejka FIFO na wartosci oczekiwane
    // -------------------------------------------------------------------------
    reg signed [DATA_W-1:0] exp_y0_re_mem [0:MAX_TESTS-1];
    reg signed [DATA_W-1:0] exp_y0_im_mem [0:MAX_TESTS-1];
    reg signed [DATA_W-1:0] exp_y1_re_mem [0:MAX_TESTS-1];
    reg signed [DATA_W-1:0] exp_y1_im_mem [0:MAX_TESTS-1];
    integer                 test_id_mem   [0:MAX_TESTS-1];

    integer wr_ptr = 0;
    integer rd_ptr = 0;
    integer pass_cnt = 0;
    integer fail_cnt = 0;

    function integer abs_val;
        input integer val;
        begin
            abs_val = (val < 0) ? -val : val;
        end
    endfunction

    task send_sample;
        input integer               t_id;
        input signed [DATA_W-1:0]    in_x0_re, in_x0_im;
        input signed [DATA_W-1:0]    in_x1_re, in_x1_im;
        input signed [TWIDDLE_W-1:0] in_tw_re, in_tw_im;
        input signed [DATA_W-1:0]    e_y0_re,  e_y0_im;
        input signed [DATA_W-1:0]    e_y1_re,  e_y1_im;
        input integer               idle_after;
        begin
            @(posedge clk);
            valid_in <= 1'b1;
            x0_re    <= in_x0_re;
            x0_im    <= in_x0_im;
            x1_re    <= in_x1_re;
            x1_im    <= in_x1_im;
            tw_re    <= in_tw_re;
            tw_im    <= in_tw_im;

            test_id_mem[wr_ptr]   = t_id;
            exp_y0_re_mem[wr_ptr] = e_y0_re;
            exp_y0_im_mem[wr_ptr] = e_y0_im;
            exp_y1_re_mem[wr_ptr] = e_y1_re;
            exp_y1_im_mem[wr_ptr] = e_y1_im;
            wr_ptr = wr_ptr + 1;

            if (idle_after > 0) begin
                repeat (idle_after) begin
                    @(posedge clk);
                    valid_in <= 1'b0;
                end
            end
        end
    endtask

    // -------------------------------------------------------------------------
    initial begin
        $dumpfile("tb/tb_BF2.vcd");
        $dumpvars(0, tb_BF2);

        rst_n    = 1'b0;
        valid_in = 1'b0;
        x0_re = 0; x0_im = 0;
        x1_re = 0; x1_im = 0;
        tw_re = 0; tw_im = 0;

        repeat (4) @(posedge clk);
        rst_n = 1'b1;
        @(posedge clk);

        // --- TEST 1: W = 1 + 0j, przerwa 1 takt po probce ---
        send_sample(1,
                    16'sd1000, 16'sd200, 16'sd400, -16'sd100, 16'sd32767, 16'sd0,
                    16'sd700,  16'sd50,  16'sd300,  16'sd150,
                    1);

        // --- TEST 2: W = 0 - 1j (-90 st), przerwa 3 takty po probce ---
        send_sample(2,
                    16'sd1000, 16'sd0,   16'sd200,  16'sd400, 16'sd0, -16'sd32768,
                    16'sd600,  16'sd200, -16'sd200, -16'sd400,
                    3);

        // --- TEST 3: W = 0.7071 - 0.7071j (-45 st), bez przerwy (back-to-back z Testem 4) ---
        send_sample(3,
                    16'sd2000, 16'sd0, 16'sd0,   16'sd0,    16'sd23170, -16'sd23170,
                    16'sd1000, 16'sd0, 16'sd707, -16'sd707,
                    0);

        // --- TEST 4: Liczby ujemne i nieparzyste (ucinanie przy /2), przerwa 2 takty ---
        send_sample(4,
                    -16'sd501, -16'sd301, -16'sd100,  16'sd100, 16'sd32767, 16'sd0,
                    -16'sd300, -16'sd100, -16'sd200, -16'sd200,
                    2);

        // =====================================================================
        // EDGE CASES (WARIANTY SKRAJNE U2 / Q1.15)
        // =====================================================================

        // --- TEST 5: Maksymalne wartosci dodatnie (+32767), przerwa 1 takt ---
        send_sample(5,
                    16'sd32767, 16'sd32767, 16'sd32767, 16'sd32767, 16'sd32767, 16'sd0,
                    16'sd32767, 16'sd32767, 16'sd0,     16'sd0,
                    1);

        // --- TEST 6: Maksymalne wartosci ujemne (-32768), przerwa 4 takty ---
        send_sample(6,
                    -16'sd32768, -16'sd32768, -16'sd32768, -16'sd32768, 16'sd32767, 16'sd0,
                    -16'sd32768, -16'sd32768, 16'sd0,      16'sd0,
                    4);

        // --- TEST 7: Maksymalna roznica (x0 = -32768, x1 = +32767) z W = -1 + 0j, bez przerwy ---
        send_sample(7,
                    -16'sd32768, -16'sd32768, 16'sd32767, 16'sd32767, -16'sd32768, 16'sd0,
                    16'sd0,      16'sd0,      16'sd32767, 16'sd32767,
                    0);

        // --- TEST 8: Pulapka U2: (-32768) * (-32768) z W = -1 + 0j, przerwa 2 takty ---
        send_sample(8,
                    -16'sd32768, 16'sd0, 16'sd0,      16'sd0, -16'sd32768, 16'sd0,
                    -16'sd16384, 16'sd0, 16'sd16384,  16'sd0,
                    2);

        // --- TEST 9: Pelne mnozenie zespolone (+45 st, duze amplitudy), przerwa 1 takt ---
        send_sample(9,
                    16'sd20000, -16'sd10000, -16'sd10000, 16'sd20000, 16'sd23170, 16'sd23170,
                    16'sd5000,   16'sd5000,   16'sd21213, 16'sd0,
                    1);

        // --- TEST 10: Szum 1 LSB / zera, zakonczenie z wyzerowanym valid_in ---
        send_sample(10,
                    16'sd1, -16'sd1, -16'sd1, 16'sd1, 16'sd23170, -16'sd23170,
                    16'sd0,  16'sd0,  16'sd0, -16'sd1,
                    0);

        @(posedge clk);
        valid_in <= 1'b0;
        repeat (10) @(posedge clk);

        // ---------------------------------------------------------------------
        // Podsumowanie symulacji
        // ---------------------------------------------------------------------
        $display("\n======================================================================");
        $display(" PODSUMOWANIE SYMULACJI BF2 (Tolerancja = +/- %0d LSB)", TOLERANCE);
        $display(" Wyslano testow : %0d | Odebrano : %0d", wr_ptr, rd_ptr);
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
    integer diff_y0_re, diff_y0_im, diff_y1_re, diff_y1_im;
    reg     test_ok;

    always @(posedge clk) begin
        if (rst_n && valid_out) begin
            if (rd_ptr >= wr_ptr) begin
                $display("[ERROR] t=%0t ns | Odebrano nadmiarowe valid_out!", $time);
                fail_cnt = fail_cnt + 1;
            end else begin
                diff_y0_re = y0_re - exp_y0_re_mem[rd_ptr];
                diff_y0_im = y0_im - exp_y0_im_mem[rd_ptr];
                diff_y1_re = y1_re - exp_y1_re_mem[rd_ptr];
                diff_y1_im = y1_im - exp_y1_im_mem[rd_ptr];

                test_ok = (abs_val(diff_y0_re) <= TOLERANCE) &&
                          (abs_val(diff_y0_im) <= TOLERANCE) &&
                          (abs_val(diff_y1_re) <= TOLERANCE) &&
                          (abs_val(diff_y1_im) <= TOLERANCE);

                if (test_ok) begin
                    pass_cnt = pass_cnt + 1;
                    $display("[PASS] Test #%0d (t=%0t ns) | y0 = %0d + j*(%0d) [err: %0d, %0d] | y1 = %0d + j*(%0d) [err: %0d, %0d]",
                             test_id_mem[rd_ptr], $time,
                             y0_re, y0_im, diff_y0_re, diff_y0_im,
                             y1_re, y1_im, diff_y1_re, diff_y1_im);
                end else begin
                    fail_cnt = fail_cnt + 1;
                    $display("[FAIL] Test #%0d (t=%0t ns):", test_id_mem[rd_ptr], $time);
                    $display("       y0: otrzymano = %0d + j*(%0d), oczekiwano = %0d + j*(%0d) [err: %0d, %0d]",
                             y0_re, y0_im, exp_y0_re_mem[rd_ptr], exp_y0_im_mem[rd_ptr], diff_y0_re, diff_y0_im);
                    $display("       y1: otrzymano = %0d + j*(%0d), oczekiwano = %0d + j*(%0d) [err: %0d, %0d]",
                             y1_re, y1_im, exp_y1_re_mem[rd_ptr], exp_y1_im_mem[rd_ptr], diff_y1_re, diff_y1_im);
                end

                rd_ptr = rd_ptr + 1;
            end
        end
    end

endmodule