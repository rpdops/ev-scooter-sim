function make_whatif()
% Sensitivity rides for the report: the same ride with one setting changed,
% to show that the AI's warning follows the physics, not the clock.
% Writes ../data/whatif/*.csv. Plot them with model/report_figures.py.
S = scooter_scenarios(); P = scooter_params();
o = fullfile(fileparts(mfilename('fullpath')), '..', 'data', 'whatif');
if ~exist(o, 'dir'), mkdir(o); end
for amb = [36 40 42 44]                 % long climb (ride 5) on hotter and cooler days
    R = S(5); R.amb(:) = amb; R.T0 = amb;
    writetable(scooter_sim(R, P), fullfile(o, sprintf('heat_amb%d.csv', amb)));
end
for st = [120 240 360]                  % internal short (ride 7) starting at different times
    R = S(7); R.fault = min(12, max(0, 0.08*(R.t - st)));
    writetable(scooter_sim(R, P), fullfile(o, sprintf('short_at%d.csv', st)));
end
for c = [1 0.5 0.15]                    % worn pack (ride 8) with less and less cooling
    R = S(8); R.cool(:) = c;
    writetable(scooter_sim(R, P), fullfile(o, sprintf('worn_cool%g.csv', c)));
end
end
