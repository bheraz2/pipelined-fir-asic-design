% =========================================================================
% fir4_gen_vectors.m — Generate stimulus + expected output test vectors
%                      for the fir4 SystemVerilog testbench.
%
% Writes two files:
%   tb/stim_vectors.hex    — input samples  (8-bit signed, hex)
%   tb/expected_vectors.hex — expected y     (11-bit signed, hex)
%
% The SV testbench reads these with $readmemh and compares cycle-by-cycle.
%
% Test patterns generated:
%   1. Impulse (64, then zeros)
%   2. Step (127 for 20 cycles)
%   3. Ramp (-128 to +127)
%   4. Low-frequency sinusoid (should pass through)
%   5. High-frequency sinusoid (should be attenuated)
%   6. Chirp (swept frequency — visual eye-candy)
%   7. Random noise
%   8. Saturation corners (+127, -128, alternating)
%
% Usage:
%   fir4_gen_vectors          % writes to tb/ directory
%   fir4_gen_vectors('plot')  % also plot all waveforms
% =========================================================================
function fir4_gen_vectors(varargin)

    do_plot = nargin > 0 && strcmpi(varargin{1}, 'plot');

    % FIR model (pre-normalized truncation, matching RTL)
    shift = 3;

    % ---- Build stimulus catalog -------------------------------------------
    stim = {};
    labels = {};

    % 1. Impulse
    s = [64 zeros(1,19)]; stim{end+1} = s; labels{end+1} = 'Impulse';

    % 2. Step
    s = [zeros(1,4) 127*ones(1,20)]; stim{end+1} = s; labels{end+1} = 'Step';

    % 3. Ramp
    s = -128:127; stim{end+1} = s; labels{end+1} = 'Ramp';

    % 4. Low-freq sinusoid (period=32 samples — well below Nyquist/4)
    n = 0:63;
    s = round(100*sin(2*pi*n/32));
    stim{end+1} = s; labels{end+1} = 'Sin (f=Fs/32, passes)';

    % 5. High-freq sinusoid (period=4 samples — near Nyquist)
    s = round(100*sin(2*pi*n/4));
    stim{end+1} = s; labels{end+1} = 'Sin (f=Fs/4, attenuated)';

    % 6. Chirp (swept from DC to Nyquist — beautiful to watch)
    t = linspace(0, 1, 128);
    s = round(100 * sin(2*pi * (0.5 + 60*t) .* t));
    s = max(min(s, 127), -128);
    stim{end+1} = s; labels{end+1} = 'Chirp (DC to Nyquist)';

    % 7. Random
    rng(42);  % reproducible
    s = randi([-128 127], 1, 64);
    stim{end+1} = s; labels{end+1} = 'Random';

    % 8. Saturation corners
    s = [127*ones(1,8) -128*ones(1,8) repmat([127 -128], 1, 8)];
    stim{end+1} = s; labels{end+1} = 'Saturation corners';

    % ---- Concatenate all patterns with 8 zeros between each ---------------
    all_x = [];
    boundaries = [];
    for k = 1:length(stim)
        boundaries(end+1) = length(all_x) + 1; %#ok<AGROW>
        all_x = [all_x stim{k} zeros(1,8)];    %#ok<AGROW>
    end
    N = length(all_x);

    % ---- Compute expected output (RTL model) --------------------------------
    all_y = fir4_rtl_model(all_x, shift);

    % ---- Write hex files ----------------------------------------------------
    stim_file = fullfile('..', 'tb', 'stim_vectors.hex');
    exp_file  = fullfile('..', 'tb', 'expected_vectors.hex');

    write_hex_signed(stim_file, all_x, 8);
    write_hex_signed(exp_file,  all_y, 11);

    fprintf('\n=== fir4 Test Vector Generator ===\n');
    fprintf('  Patterns    : %d\n', length(stim));
    fprintf('  Total samples: %d\n', N);
    fprintf('  Stimulus     : %s\n', stim_file);
    fprintf('  Expected     : %s\n', exp_file);
    fprintf('  Patterns:\n');
    for k = 1:length(stim)
        fprintf('    %2d. %-30s  %4d samples\n', k, labels{k}, length(stim{k}));
    end
    fprintf('\n');

    % ---- Plots --------------------------------------------------------------
    if do_plot
        figure('Name', 'fir4 Test Vectors — All Patterns', ...
               'Position', [50 50 1200 800]);

        nplots = length(stim);
        rows = ceil(nplots / 2);

        for k = 1:nplots
            subplot(rows, 2, k);
            x_k = stim{k};
            y_k = fir4_rtl_model(x_k, shift);

            plot(0:length(x_k)-1, x_k, 'Color', [0.6 0.6 0.6], 'LineWidth', 0.8);
            hold on;
            plot(0:length(x_k)-1, y_k, 'b', 'LineWidth', 1.5);
            title(labels{k}, 'FontSize', 10);
            xlabel('Sample'); ylabel('Amplitude');
            legend('Input', 'Output', 'Location', 'best', 'FontSize', 7);
            grid on;
            ylim([-140 140]);
        end

        sgtitle('fir4 Test Vectors — Input (gray) vs Filtered Output (blue)', ...
                'FontSize', 13, 'FontWeight', 'bold');
    end
end

% =========================================================================
function y = fir4_rtl_model(x, shift)
    N = length(x);
    y = zeros(1, N);
    d = zeros(1, 4);
    for n = 1:N
        d = [x(n) d(1:3)];
        sum_a  = d(1) + d(4);
        prod_b = (d(2) + d(3)) * 3;
        y(n) = floor((sum_a + prod_b) / 2^shift);
    end
end

% =========================================================================
function write_hex_signed(filename, data, nbits)
    fid = fopen(filename, 'w');
    mask = 2^nbits - 1;
    for i = 1:length(data)
        val = data(i);
        if val < 0
            val = bitand(val + 2^nbits, mask);  % two's complement
        else
            val = bitand(val, mask);
        end
        fmt = sprintf('%%0%dX\n', ceil(nbits/4));
        fprintf(fid, fmt, val);
    end
    fclose(fid);
end
