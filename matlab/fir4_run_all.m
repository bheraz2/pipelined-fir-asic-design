% =========================================================================
% fir4_run_all.m — Master launcher: golden model + test vectors + visuals
%
% Runs all three MATLAB scripts in sequence and saves all figures as PDFs
% for inclusion in the student's quiz write-up.
%
% Usage (from the matlab/ directory on volta):
%   cd ~/EXAMPLES/SOLUTION/matlab
%   matlab -batch "fir4_run_all"
%
% Or interactively:
%   >> fir4_run_all
%
% Output files:
%   tb/stim_vectors.hex         — stimulus file for the SV testbench
%   tb/expected_vectors.hex     — expected output file
%   matlab/fig1_freq_response.pdf
%   matlab/fig2_pole_zero.pdf
%   matlab/fig3_impulse.pdf
%   matlab/fig4_chirp.pdf
%   matlab/fig5_spectrogram.pdf
%   matlab/fig6_quant_error.pdf
% =========================================================================

fprintf('\n');
fprintf('========================================================\n');
fprintf('  fir4 MATLAB Analysis Suite\n');
fprintf('  Running: golden model → test vectors → visualization\n');
fprintf('========================================================\n\n');

% ---- 1. Golden model -------------------------------------------------------
fprintf('===== [1/3] Golden Reference Model =====\n');
fir4_golden('plot');

% ---- 2. Test vector generation ----------------------------------------------
fprintf('===== [2/3] Test Vector Generation =====\n');
fir4_gen_vectors('plot');

% ---- 3. Visualization suite ------------------------------------------------
fprintf('===== [3/3] Visualization Suite =====\n');
fir4_visualize;

% ---- Save all figures as PDF ------------------------------------------------
fprintf('\n===== Saving figures as PDF =====\n');
figs = findall(0, 'Type', 'figure');
names = {'fig6_quant_error', 'fig5_spectrogram', 'fig4_chirp', ...
         'fig3_impulse', 'fig2_pole_zero', 'fig1_freq_response', ...
         'fig_golden', 'fig_vectors'};

for i = 1:length(figs)
    if i <= length(names)
        fname = names{i};
    else
        fname = sprintf('fig_extra_%d', i);
    end
    exportgraphics(figs(i), [fname '.pdf'], 'ContentType', 'vector');
    fprintf('  saved: %s.pdf\n', fname);
end

fprintf('\n========================================================\n');
fprintf('  Done! All figures saved as PDF in matlab/\n');
fprintf('  Test vectors written to tb/stim_vectors.hex\n');
fprintf('  and tb/expected_vectors.hex\n');
fprintf('========================================================\n\n');
