% Makes all 8 CSV files and prints a summary.
here = fileparts(mfilename('fullpath'));
P = scooter_params();  S = scooter_scenarios();
out = fullfile(here, '..', 'data');
if ~isfolder(out), mkdir(out); end

fprintf('%-37s %13s %13s %14s %9s %8s %8s\n', 'scenario', 'bench V', 'current A', 'cell temp C', 'max dT/dt', 'SOC end', 't>60C');
for k = 1:numel(S)
    T9 = scooter_sim(S(k), P);
    writetable(T9, fullfile(out, [S(k).name '.csv']));
    t60 = firstTime(T9.time_s, T9.cell_temperature_C >= P.Tcrit);
    tg  = firstTime(T9.time_s, T9.temperature_gradient_C >= P.gradAlert);
    t45 = firstTime(T9.time_s, T9.cell_temperature_C >= P.Twarn);
    fprintf('%-37s %5.2f-%5.2f  %5.2f-%5.2f  %5.1f ->%5.1f  %8.4f %8.1f   dT:%s 45:%s 60:%s\n', S(k).name, ...
        min(T9.voltage_V), max(T9.voltage_V), min(T9.current_A), max(T9.current_A), ...
        T9.cell_temperature_C(1), max(T9.cell_temperature_C), max(T9.temperature_gradient_C), ...
        T9.SOC_percent(end), num2str(tg), num2str(t45), num2str(t60));
end

[~, X] = scooter_sim(S(1), P);
whkm = X.energy_Wh(end) / X.distance_km(end);
fprintf('\nCity ride: %.1f Wh/km, so about %.0f km on a full %.2f kWh battery.\n', whkm, P.packWh/whkm, P.packWh/1000);

function s = firstTime(t, hit)
s = t(find(hit, 1));
if isempty(s), s = NaN; end
end
