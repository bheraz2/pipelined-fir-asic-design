% =========================================================================
% fir4_golden.m — Golden reference model for the 4-tap symmetric FIR
%
% Implements BOTH the exact and pre-normalized (truncated) versions so
% students can see exactly where the rounding error comes from.
%
% Usage:
%   fir4_golden            % run with defaults, print comparison table
%   fir4_golden('plot')    % also generate impulse/step overlay plots
% =========================================================================
function fir4_golden(varargin)

    do_plot = nargin > 0 && strcmpi(varargin{1}, 'plot');

    % ---- Filter coefficients ------------------------------------------------
    coeffs = [1 3 3 1];          % binomial low-pass
    norm   = sum(coeffs);        % 8
    shift  = log2(norm);         % 3
    fprintf('\n=== fir4 Golden Reference Model ===\n');
    fprintf('Coefficients : [%s]\n', num2str(coeffs));
    fprintf('Normalization: /%-d  (>>>%d)\n\n', norm, shift);

    % ---- Exact model (floating-point reference) -----------------------------
    b_exact = coeffs / norm;     % [0.125 0.375 0.375 0.125]

    % ---- RTL model: pre-normalized truncation (matches fir4.sv) -------------
    % y = floor(sum_a/8) + floor(prod_b/8)
    % where sum_a = x[n]+x[n-3], prod_b = (x[n-1]+x[n-2])*3
    rtl_filter = @(x) fir4_rtl_model(x, shift);

    % ---- Test 1: Impulse response ------------------------------------------
    fprintf('--- Impulse Response (x = [64, 0, 0, 0, 0, 0, 0, 0]) ---\n');
    x_imp = [64 zeros(1,7)];
    y_exact_imp = filter(b_exact, 1, x_imp);
    y_rtl_imp   = rtl_filter(x_imp);

    fprintf('  %-8s  %-12s  %-12s  %-8s\n', 'Sample', 'Exact', 'RTL(trunc)', 'Error');
    fprintf('  %-8s  %-12s  %-12s  %-8s\n', '------', '-----', '----------', '-----');
    for i = 1:length(x_imp)
        err = y_rtl_imp(i) - y_exact_imp(i);
        fprintf('  y[%d]     %8.3f      %8d      %+.3f\n', ...
                i-1, y_exact_imp(i), y_rtl_imp(i), err);
    end

    % ---- Test 2: Step response ----------------------------------------------
    fprintf('\n--- Step Response (x = 127 for 12 cycles) ---\n');
    x_step = 127 * ones(1, 12);
    y_exact_step = filter(b_exact, 1, x_step);
    y_rtl_step   = rtl_filter(x_step);

    fprintf('  %-8s  %-12s  %-12s  %-8s\n', 'Sample', 'Exact', 'RTL(trunc)', 'Error');
    fprintf('  %-8s  %-12s  %-12s  %-8s\n', '------', '-----', '----------', '-----');
    for i = 1:length(x_step)
        err = y_rtl_step(i) - y_exact_step(i);
        fprintf('  y[%d]    %8.3f      %8d      %+.3f\n', ...
                i-1, y_exact_step(i), y_rtl_step(i), err);
    end
    fprintf('  Steady-state: exact=%.1f, RTL=%d (diff=%+.1f due to truncation)\n\n', ...
            y_exact_step(end), y_rtl_step(end), ...
            y_rtl_step(end) - y_exact_step(end));

    % ---- Test 3: Sinusoid ---------------------------------------------------
    fprintf('--- Sinusoid (x = 100*sin, 64 samples) ---\n');
    n = 0:63;
    x_sin = round(100 * sin(2*pi*n/16));    % 8-bit range friendly
    x_sin = max(min(x_sin, 127), -128);     % clip to 8-bit signed
    y_exact_sin = filter(b_exact, 1, x_sin);
    y_rtl_sin   = rtl_filter(x_sin);
    max_err = max(abs(y_rtl_sin - round(y_exact_sin)));
    fprintf('  Max |error| over 64 samples: %d LSB\n\n', max_err);

    % ---- Plots --------------------------------------------------------------
    if do_plot
        figure('Name', 'fir4 Golden Model — Impulse & Step', ...
               'Position', [100 100 900 600]);

        subplot(2,2,1);
        stem(0:length(x_imp)-1, y_exact_imp, 'b', 'LineWidth', 1.5); hold on;
        stem(0:length(x_imp)-1, y_rtl_imp, 'r--', 'LineWidth', 1.2);
        title('Impulse Response'); xlabel('Sample'); ylabel('y');
        legend('Exact (float)', 'RTL (truncated)', 'Location', 'best');
        grid on;

        subplot(2,2,2);
        plot(0:length(x_step)-1, y_exact_step, 'b-o', 'LineWidth', 1.5); hold on;
        stem(0:length(x_step)-1, y_rtl_step, 'r', 'LineWidth', 1.2);
        title('Step Response (x=127)'); xlabel('Sample'); ylabel('y');
        legend('Exact', 'RTL', 'Location', 'best');
        grid on;

        subplot(2,2,3);
        plot(n, x_sin, 'k', 'LineWidth', 0.8); hold on;
        plot(n, y_exact_sin, 'b', 'LineWidth', 1.5);
        plot(n, y_rtl_sin, 'r--', 'LineWidth', 1.2);
        title('Sinusoid Filtering'); xlabel('Sample');
        legend('Input', 'Exact', 'RTL', 'Location', 'best');
        grid on;

        subplot(2,2,4);
        err_sin = y_rtl_sin - round(y_exact_sin);
        stem(n, err_sin, 'r', 'LineWidth', 1);
        title('Truncation Error (RTL - Exact)'); xlabel('Sample'); ylabel('Error (LSB)');
        grid on;

        sgtitle('fir4 Golden Model Comparison', 'FontSize', 14, 'FontWeight', 'bold');
        fprintf('  Plots displayed. Close the figure window to continue.\n\n');
    end
end

% =========================================================================
% RTL-equivalent model: pre-normalized truncation (matches fir4.sv)
% =========================================================================
function y = fir4_rtl_model(x, shift)
    N = length(x);
    y = zeros(1, N);

    % Delay line
    d = zeros(1, 4);   % [x[n], x[n-1], x[n-2], x[n-3]]

    for n = 1:N
        % Shift delay line
        d = [x(n) d(1:3)];

        % Symmetric pre-adds (9-bit signed)
        sum_a = d(1) + d(4);        % x[n]   + x[n-3]
        sum_b = d(2) + d(3);        % x[n-1] + x[n-2]

        % Multiply-by-3 (11-bit, sign-extended)
        prod_b = sum_b * 3;

        % Exact arithmetic: add first, then normalize (matches RTL)
        y(n) = floor((sum_a + prod_b) / 2^shift);
    end
end
