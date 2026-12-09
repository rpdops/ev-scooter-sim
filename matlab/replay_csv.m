function replay_csv(name, startAt, speedup)
% Streams a saved ride to the backend, one sample per second.
%   replay_csv('condition_normal_ideal_zone')
%   replay_csv('condition_high_temperature_gradient', 230)     start at t = 230 s
%   replay_csv('condition_high_temperature_gradient', 230, 2)  and play 2x faster
if nargin < 2, startAt = 0; end
if nargin < 3, speedup = 1; end
file = char(name);
if ~endsWith(file, '.csv'), file = [file '.csv']; end
if ~isfile(file), file = fullfile(fileparts(mfilename('fullpath')), '..', 'data', file); end
T = readtable(file);
T = T(T.time_s >= startAt, :);
fprintf('Streaming %d samples. Ctrl+C stops.\n', height(T));
fails = 0;
for k = 1:height(T)
    tick = tic;
    r = T(k, :);
    ok = push_telemetry(r.SOC_percent, r.voltage_V, r.current_A, r.power_W, r.cell_temperature_C, ...
        r.ambient_temperature_C, r.temperature_gradient_C, r.heat_generation_W);
    fails = (fails + 1) * ~ok;
    if fails >= 3, error('The backend is not answering. Start the server, then try again.'); end
    fprintf('t=%3d s  SOC %5.1f%%  %5.1f C  dT/dt %+.3f C/s\n', r.time_s, r.SOC_percent, ...
        r.cell_temperature_C, r.temperature_gradient_C);
    pause(max(0, 1/speedup - toc(tick)));
end
end
