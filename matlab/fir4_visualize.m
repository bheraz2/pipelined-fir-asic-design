% =========================================================================
% fir4_visualize.m — Interactive visualization suite for the fir4 FIR
%
% Generates 6 publication-quality figures that together tell the complete
% story of the [1,3,3,1]/8 binomial filter. Students can explore each
% figure interactively (zoom, data cursor, etc.) to build intuition
% about what the filter does and why the pipeline matters.
%
% Usage:
%   fir4_visualize          % generate all 6 figures
%
% Figures:
%   1. Frequency response (magnitude + phase) with design annotations
%   2. Pole-zero plot (z-plane)
%   3. Impulse response: exact vs RTL with truncation error overlay
%   4. Chirp test: time-domain input vs output (the "wow" plot)
%   5. Spectrogram: before and after filtering
%   6. Quantization error analysis (histogram + autocorrelation)
% =========================================================================
function fir4_visualize()

    % ---- Filter definition --------------------------------------------------
    b = [1 3 3 1] / 8;          % floating-point coefficients
    a = 1;                       % FIR → no feedback
    Fs = 300e6;                  % 300 MHz sample rate (matches SDC)

    fprintf('\n=== fir4 Visualization Suite ===\n');
    fprintf('Filter: H(z) = (1 + 3z^{-1} + 3z^{-2} + z^{-3}) / 8\n');
    fprintf('Sample rate: %.0f MHz\n\n', Fs/1e6);

    % =====================================================================
    % FIGURE 1: Frequency Response
    % =====================================================================
    figure('Name', 'Fig 1: Frequency Response', ...
           'Position', [50 400 800 500], 'Color', 'w');

    [H, w] = freqz(b, a, 1024);
    f = w / (2*pi) * Fs / 1e6;       % frequency in MHz

    subplot(2,1,1);
    plot(f, 20*log10(abs(H)), 'b', 'LineWidth', 2);
    hold on;
    yline(-3, 'r--', '-3 dB', 'LineWidth', 1, 'LabelHorizontalAlignment', 'left');
    yline(-20, 'Color', [0.5 0.5 0.5], 'LineStyle', ':', 'LineWidth', 0.8);
    xlabel('Frequency (MHz)');
    ylabel('Magnitude (dB)');
    title('Magnitude Response — [1,3,3,1]/8 Binomial Low-Pass');
    grid on; xlim([0 Fs/2/1e6]);
    ylim([-40 5]);

    % Find and annotate -3 dB point
    mag_db = 20*log10(abs(H));
    idx_3dB = find(mag_db <= -3, 1, 'first');
    if ~isempty(idx_3dB)
        f_3dB = f(idx_3dB);
        plot(f_3dB, -3, 'ro', 'MarkerSize', 10, 'LineWidth', 2);
        text(f_3dB + 5, -1, sprintf('f_{-3dB} = %.1f MHz', f_3dB), ...
             'FontSize', 10, 'Color', 'r');
    end

    subplot(2,1,2);
    plot(f, unwrap(angle(H)) * 180/pi, 'Color', [0.8 0.2 0.2], 'LineWidth', 2);
    xlabel('Frequency (MHz)');
    ylabel('Phase (degrees)');
    title('Phase Response');
    grid on; xlim([0 Fs/2/1e6]);

    sgtitle('Figure 1: Frequency Response', 'FontSize', 14, 'FontWeight', 'bold');

    % =====================================================================
    % FIGURE 2: Pole-Zero Plot
    % =====================================================================
    figure('Name', 'Fig 2: Pole-Zero Plot', ...
           'Position', [100 350 500 500], 'Color', 'w');

    z_roots = roots(b * 8);     % zeros of unnormalized polynomial
    p_roots = roots(a);         % poles (just z=0 for FIR)

    theta = linspace(0, 2*pi, 200);
    plot(cos(theta), sin(theta), 'k--', 'LineWidth', 0.8); hold on;
    plot(real(z_roots), imag(z_roots), 'bo', 'MarkerSize', 12, 'LineWidth', 2);
    if ~isempty(p_roots)
        plot(real(p_roots), imag(p_roots), 'rx', 'MarkerSize', 12, 'LineWidth', 2);
    end
    % Mark the 3 zeros at z = -1 (triple zero)
    plot(-1, 0, 'bo', 'MarkerSize', 16, 'LineWidth', 3);
    text(-1.15, 0.15, 'Triple zero at z = -1', 'FontSize', 10, 'Color', 'b');
    text(-1.15, -0.15, '(Nyquist null)', 'FontSize', 9, 'Color', [0.4 0.4 0.4]);

    plot(0, 0, 'rx', 'MarkerSize', 12, 'LineWidth', 2);   % 3 poles at origin
    axis equal; grid on;
    xlabel('Real'); ylabel('Imaginary');
    title({'Pole-Zero Plot (z-plane)', ...
           'FIR: 3 zeros at z=-1 → perfect null at Nyquist'}, ...
           'FontSize', 12);
    legend('Unit circle', 'Zeros', 'Poles', 'Location', 'best');

    % =====================================================================
    % FIGURE 3: Impulse Response — Exact vs RTL
    % =====================================================================
    figure('Name', 'Fig 3: Impulse Response', ...
           'Position', [150 300 800 400], 'Color', 'w');

    x_imp = [64 zeros(1, 11)];
    y_exact = filter(b, a, x_imp);
    y_rtl   = fir4_rtl(x_imp);
    n_imp = 0:length(x_imp)-1;

    subplot(1,2,1);
    stem(n_imp, y_exact, 'b', 'LineWidth', 2, 'MarkerSize', 8); hold on;
    stem(n_imp, y_rtl, 'r--', 'LineWidth', 1.5, 'MarkerSize', 6);
    xlabel('Sample'); ylabel('y');
    title('Impulse Response (x[0]=64)');
    legend('Exact (float)', 'RTL (truncated)', 'Location', 'best');
    grid on;

    subplot(1,2,2);
    err = y_rtl - round(y_exact);
    stem(n_imp, err, 'Color', [0.8 0 0], 'LineWidth', 2);
    xlabel('Sample'); ylabel('Error (LSB)');
    title('Truncation Error');
    grid on;

    sgtitle('Figure 3: Impulse Response', 'FontSize', 14, 'FontWeight', 'bold');

    % =====================================================================
    % FIGURE 4: Chirp Test — The "Wow" Plot
    % =====================================================================
    figure('Name', 'Fig 4: Chirp Filtering', ...
           'Position', [200 250 1000 500], 'Color', 'w');

    N_chirp = 256;
    t = linspace(0, 1, N_chirp);
    x_chirp = round(100 * sin(2*pi * (0.5 + 60*t) .* t));
    x_chirp = max(min(x_chirp, 127), -128);
    y_chirp_exact = filter(b, a, x_chirp);
    y_chirp_rtl   = fir4_rtl(x_chirp);

    subplot(2,1,1);
    plot(0:N_chirp-1, x_chirp, 'Color', [0.6 0.6 0.6], 'LineWidth', 0.8); hold on;
    plot(0:N_chirp-1, y_chirp_exact, 'b', 'LineWidth', 1.5);
    title('Chirp Input (gray) vs Filtered Output (blue)');
    xlabel('Sample'); ylabel('Amplitude');
    legend('Input chirp', 'Filtered (exact)', 'Location', 'best');
    grid on;

    subplot(2,1,2);
    area(0:N_chirp-1, abs(x_chirp), 'FaceColor', [0.9 0.9 0.9], 'EdgeColor', 'none'); hold on;
    area(0:N_chirp-1, abs(y_chirp_rtl), 'FaceColor', [0.7 0.8 1.0], 'EdgeColor', 'none');
    plot(0:N_chirp-1, abs(x_chirp), 'Color', [0.6 0.6 0.6]);
    plot(0:N_chirp-1, abs(y_chirp_rtl), 'b', 'LineWidth', 1.5);
    title('Envelope: filter attenuates HIGH frequencies (right side)');
    xlabel('Sample'); ylabel('|Amplitude|');
    legend('Input envelope', 'Output envelope', 'Location', 'best');
    grid on;

    sgtitle({'Figure 4: Chirp Test — Frequency Sweep', ...
             'Low frequencies (left) pass, high frequencies (right) are attenuated'}, ...
             'FontSize', 13, 'FontWeight', 'bold');

    % =====================================================================
    % FIGURE 5: Spectrogram Before/After
    % =====================================================================
    figure('Name', 'Fig 5: Spectrogram', ...
           'Position', [250 200 900 500], 'Color', 'w');

    nfft = 32;
    noverlap = 28;

    subplot(1,2,1);
    spectrogram(double(x_chirp), nfft, noverlap, nfft, Fs/1e6, 'yaxis');
    title('INPUT Spectrogram');
    colorbar; caxis([-30 30]);

    subplot(1,2,2);
    spectrogram(y_chirp_rtl, nfft, noverlap, nfft, Fs/1e6, 'yaxis');
    title('OUTPUT Spectrogram (after fir4)');
    colorbar; caxis([-30 30]);

    sgtitle({'Figure 5: Spectrogram — Chirp Before vs After Filtering', ...
             'High-frequency energy (top-right) is removed by the low-pass'}, ...
             'FontSize', 13, 'FontWeight', 'bold');

    % =====================================================================
    % FIGURE 6: Quantization Error Analysis
    % =====================================================================
    figure('Name', 'Fig 6: Quantization Error', ...
           'Position', [300 150 900 450], 'Color', 'w');

    % Use random input for statistical analysis
    rng(42);
    x_rand = randi([-128 127], 1, 1024);
    y_exact_rand = filter(b, a, double(x_rand));
    y_rtl_rand   = fir4_rtl(x_rand);
    q_err = y_rtl_rand - round(y_exact_rand);

    subplot(1,3,1);
    histogram(q_err, 'BinWidth', 1, 'FaceColor', [0.8 0.2 0.2], ...
              'EdgeColor', 'w', 'FaceAlpha', 0.8);
    xlabel('Error (LSB)'); ylabel('Count');
    title('Error Histogram');
    grid on;

    subplot(1,3,2);
    [acf, lags] = xcorr(q_err, 20, 'coeff');
    stem(lags, acf, 'b', 'LineWidth', 1.5);
    xlabel('Lag'); ylabel('Autocorrelation');
    title('Error Autocorrelation');
    grid on;

    subplot(1,3,3);
    plot(y_exact_rand, y_rtl_rand, 'b.', 'MarkerSize', 3);
    hold on;
    lims = [min(y_exact_rand)-5 max(y_exact_rand)+5];
    plot(lims, lims, 'r--', 'LineWidth', 1);
    xlabel('Exact output'); ylabel('RTL output');
    title('RTL vs Exact (45° = perfect)');
    axis equal; grid on;
    xlim(lims); ylim(lims);

    sgtitle({'Figure 6: Quantization Error Analysis (1024 random samples)', ...
             sprintf('Mean error = %.3f LSB, Max |error| = %d LSB, Std = %.3f LSB', ...
             mean(q_err), max(abs(q_err)), std(q_err))}, ...
             'FontSize', 12, 'FontWeight', 'bold');

    fprintf('All 6 figures generated. Explore them interactively!\n\n');
end

% =========================================================================
function y = fir4_rtl(x)
    % RTL-equivalent model with pre-normalized truncation
    N = length(x);
    y = zeros(1, N);
    d = zeros(1, 4);
    for n = 1:N
        d = [x(n) d(1:3)];
        sum_a  = d(1) + d(4);
        prod_b = (d(2) + d(3)) * 3;
        y(n) = floor((sum_a + prod_b) / 8);
    end
end
