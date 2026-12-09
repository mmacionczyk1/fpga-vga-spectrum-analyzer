`timescale 1ns / 1ps

module tb_FFT_core;
    localparam integer N_FFT = 512;
    localparam integer DATA_W = 16;
    localparam integer TWIDDLE_W = 18;
    localparam integer BF2_LATENCY = 3;
    localparam integer LOGN = $clog2(N_FFT);

    localparam integer NF = 6; // liczba ramek testowych
    localparam integer N_FLUSH = 2; // ramki zer po testowych
    localparam integer N_IN = NF * N_FFT;
    localparam integer N_TOTAL = (NF + N_FLUSH) * N_FFT;

    localparam real PI = 3.141592653589793;
    localparam real TOL = 8.0; // tolerancja lsb

    reg clk;
    reg rst_n;
    reg valid_in;
    reg signed [DATA_W-1:0] x_re_in;
    reg signed [DATA_W-1:0] x_im_in;

    wire valid_out;
    wire signed [DATA_W-1:0] y_re_out;
    wire signed [DATA_W-1:0] y_im_out;

    // wejscia, wartosci oczekiwane, wyjscia
    reg  signed [DATA_W-1:0] in_re [0:N_IN-1];
    reg  signed [DATA_W-1:0] in_im [0:N_IN-1];
    real exp_re [0:N_IN-1];
    real exp_im [0:N_IN-1];
    reg signed [DATA_W-1:0] out_re [0:N_TOTAL-1];
    reg signed [DATA_W-1:0] out_im [0:N_TOTAL-1];

    integer out_cnt;
    integer err_x;
    integer err_gap;
    reg started;
    reg driving;

    FFT_core #(
        .N_SAMPLES_FFT(N_FFT),
        .DATA_W(DATA_W),
        .TWIDDLE_W (TWIDDLE_W),
        .BF2_LATENCY(BF2_LATENCY)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .valid_in(valid_in),
        .x_re_in(x_re_in),
        .x_im_in(x_im_in),
        .valid_out(valid_out),
        .y_re_out(y_re_out),
        .y_im_out(y_im_out)
    );

    // zegar 100 MHz
    initial begin
        clk = 1'b0;
        forever #5 clk = ~clk;
    end

    // odwrocenie bitow indeksu
    function integer bitrev(input integer v);
        integer b;
        begin
            bitrev = 0;
            for (b = 0; b < LOGN; b = b + 1)
                if (v & (1 << b))
                    bitrev = bitrev | (1 << (LOGN - 1 - b));
        end
    endfunction

    // zmienne robocze glownego bloku
    integer f, n, k, i, m, b, idx, r, seed;
    integer frame_err, total_err;
    real xr, xi, th, sr, si, d_re, d_im, max_err, g_max_err;

    initial begin
        out_cnt = 0;
        err_x = 0;
        err_gap = 0;
        started = 1'b0;
        driving = 1'b0;
        seed = 32'h1234;
        total_err = 0;
        g_max_err = 0.0;

        //  wektory wejsciowe 
        for (f = 0; f < NF; f = f + 1) begin
            for (n = 0; n < N_FFT; n = n + 1) begin
                idx = f * N_FFT + n;
                xr = 0.0;
                xi = 0.0;
                case (f)
                    0: xr = 1000.0; // DC
                    1: xr = 1000.0 * $cos(2.0 * PI * 1.0 * n / N_FFT); // cos, k=1
                    2: xr = (n == 0) ? 8000.0 : 0.0; // impuls
                    3: begin // exp(+j), k=3
                        xr = 4000.0 * $cos(2.0 * PI * 3.0 * n / N_FFT);
                        xi = 4000.0 * $sin(2.0 * PI * 3.0 * n / N_FFT);
                    end
                    4: begin // losowe +-4000
                        r = $random(seed); xr = r % 4001;
                        r = $random(seed); xi = r % 4001;
                    end
                    default: begin // losowe +-12000
                        r = $random(seed); xr = r % 12001;
                        r = $random(seed); xi = r % 12001;
                    end
                endcase
                in_re[idx] = $rtoi(xr);
                in_im[idx] = $rtoi(xi);
            end
        end

        //  model
        for (f = 0; f < NF; f = f + 1) begin
            for (k = 0; k < N_FFT; k = k + 1) begin
                sr = 0.0;
                si = 0.0;
                for (n = 0; n < N_FFT; n = n + 1) begin
                    idx = f * N_FFT + n;
                    th = 2.0 * PI * k * n / N_FFT;
                    sr = sr + $itor(in_re[idx]) * $cos(th) + $itor(in_im[idx]) * $sin(th);
                    si = si + $itor(in_im[idx]) * $cos(th) - $itor(in_re[idx]) * $sin(th);
                end
                exp_re[f * N_FFT + k] = sr / N_FFT;
                exp_im[f * N_FFT + k] = si / N_FFT;
            end
        end

        // reset 
        rst_n = 1'b0;
        valid_in = 1'b0;
        x_re_in = {DATA_W{1'b0}};
        x_im_in = {DATA_W{1'b0}};
        repeat (4) @(posedge clk);
        rst_n <= 1'b1;
        repeat (2) @(posedge clk);

        // strumien ciagly ramki + flush
        driving <= 1'b1;
        for (i = 0; i < N_TOTAL; i = i + 1) begin
            @(posedge clk);
            valid_in <= 1'b1;
            if (i < N_IN) begin
                x_re_in <= in_re[i];
                x_im_in <= in_im[i];
            end else begin
                x_re_in <= {DATA_W{1'b0}};
                x_im_in <= {DATA_W{1'b0}};
            end
        end
        @(posedge clk);
        valid_in <= 1'b0;
        x_re_in <= {DATA_W{1'b0}};
        x_im_in <= {DATA_W{1'b0}};
        driving <= 1'b0;

        repeat (100) @(posedge clk);

        // porownanie 
        $display("");
        $display("=== Odebrano %0d probek (oczekiwano min. %0d) ===", out_cnt, N_IN);

        if (out_cnt < N_IN) begin
            $display("FAIL: za malo probek na wyjsciu.");
            total_err = total_err + 1;
        end else begin
            for (f = 0; f < NF; f = f + 1) begin
                frame_err = 0;
                max_err   = 0.0;
                $display("--- Ramka %0d ---", f);
                for (m = 0; m < N_FFT; m = m + 1) begin
                    b = bitrev(m);   // wyjscie nr m to bin bitrev(m)
                    d_re = $itor(out_re[f * N_FFT + m]) - exp_re[f * N_FFT + b];
                    d_im = $itor(out_im[f * N_FFT + m]) - exp_im[f * N_FFT + b];
                    if (d_re < 0.0) d_re = -d_re;
                    if (d_im < 0.0) d_im = -d_im;
                    if (d_re > max_err) max_err = d_re;
                    if (d_im > max_err) max_err = d_im;
                    if (d_re > TOL || d_im > TOL) frame_err = frame_err + 1;

                    $display("  out[%2d] bin %2d | re=%6d (exp %9.2f) | im=%6d (exp %9.2f)%s",
                             m, b,
                             out_re[f * N_FFT + m], exp_re[f * N_FFT + b],
                             out_im[f * N_FFT + m], exp_im[f * N_FFT + b],
                             (d_re > TOL || d_im > TOL) ? "  <-- BLAD" : "");
                end
                if (max_err > g_max_err) g_max_err = max_err;
                total_err = total_err + frame_err;
                $display("  ramka %0d: %s (max blad = %0.2f LSB, bledne probki: %0d)",
                         f, (frame_err == 0) ? "PASS" : "FAIL", max_err, frame_err);
            end
        end

        if (err_x   != 0) begin
            $display("FAIL: %0d probek z X/Z na wyjsciu.", err_x);
            total_err = total_err + err_x;
        end
        if (err_gap != 0) begin
            $display("FAIL: %0d taktow bez valid_out w srodku ciaglego strumienia.", err_gap);
            total_err = total_err + err_gap;
        end

        $display("");
        if (total_err == 0)
            $display("##### TEST PASSED (max blad = %0.2f LSB, tolerancja = %0.1f) #####", g_max_err, TOL);
        else
            $display("##### TEST FAILED (%0d bledow) #####", total_err);

        $finish;
    end

    // monitor wyjscia
    always @(posedge clk) begin
        if (rst_n) begin
            if (valid_out) begin
                started <= 1'b1;
                if (^y_re_out === 1'bx || ^y_im_out === 1'bx) begin
                    err_x = err_x + 1;
                    $display("t=%0t | X/Z na wyjsciu (probka %0d)", $time, out_cnt);
                end
                if (out_cnt < N_TOTAL) begin
                    out_re[out_cnt] = y_re_out;
                    out_im[out_cnt] = y_im_out;
                end
                out_cnt = out_cnt + 1;
            end else if (started && driving) begin
                err_gap = err_gap + 1;
            end
        end
    end

endmodule