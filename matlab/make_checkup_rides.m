function make_checkup_rides()
% Makes the 3 check-up demo rides in ../data. In each one the AI warns, the rider
% stops, and the battery check-up finds out why the battery is hot.
%   checkup_fault    one cell has an internal short
%   checkup_hard     an old pack on a long climb. No fault
%   checkup_blocked  the cooling is blocked. No fault
P = scooter_params();
base = scooter_scenarios();

F = base(7);                                         % the internal short
H = base(8);  H.T0 = 41;                             % worn pack, already hot from climbing
B = base(5);  B.T0 = 44;  B.amb(:) = 38;  B.cool(:) = 0.03;

% The second when the AI first warns on each ride. After changing a ride, check
% these against what model/score_rides.py prints.
a = save_ride('checkup_fault', F, 272, 3, P);
b = save_ride('checkup_hard', H, 33, 3, P);
c = save_ride('checkup_blocked', B, 78, 1, P);       % a fan cannot help a blocked pack
draw(a, b, c);
end

function T = save_ride(name, S, stop, fan, P)
t = S.t;
S.v = S.v .* min(1, max(0, 1 - (t - stop)/5));       % brake to a stop in 5 s
S.a = [0; diff(S.v)];
S.grade(t >= stop) = 0;                              % stopped, so the hill no longer matters
fan_on = t >= stop + 60 & t < stop + 300;
S.cool(fan_on) = S.cool(fan_on) * fan;
T9 = scooter_sim(S, P);
writetable(T9, fullfile(fileparts(mfilename('fullpath')), '..', 'data', [name '.csv']));
T = T9.cell_temperature_C(stop + (-19:151));
fprintf('%-16s stops at %d s, %.1f C. 60 s later %.1f C. 120 s later %.1f C\n', name, stop, ...
    T9.cell_temperature_C(stop+1), T9.cell_temperature_C(stop+61), T9.cell_temperature_C(stop+121));
end

function draw(fault, hard, blocked)                  % chart for the slides
t = -20:150;  ink = '#191919';  grey = '#666666';
f = figure('Visible', 'off', 'Color', 'w', 'Position', [50 50 1300 760], 'Theme', 'light');
ax = axes(f);  hold on
patch([0 60 60 0], [28 28 52 52], [.94 .95 .97], 'EdgeColor', 'none');
patch([60 120 120 60], [28 28 52 52], [.97 .975 .985], 'EdgeColor', 'none');
text(30, 51, 'Load off', 'FontSize', 15, 'Color', grey, 'HorizontalAlignment', 'center');
text(90, 51, 'Fan on', 'FontSize', 15, 'Color', grey, 'HorizontalAlignment', 'center');
plot(t, blocked, 'Color', '#e0912b', 'LineWidth', 3);
plot(t, hard, 'Color', '#257de0', 'LineWidth', 3);
plot(t, fault, 'Color', '#d8383a', 'LineWidth', 3);
text(154, blocked(end), 'Blocked cooling', 'FontSize', 15, 'Color', ink, 'BackgroundColor', 'w');
text(154, hard(end), 'Hard riding', 'FontSize', 15, 'Color', ink, 'BackgroundColor', 'w');
text(154, fault(end), 'Cell fault', 'FontSize', 15, 'FontWeight', 'bold', 'Color', ink);
text(4, fault(21) - 1, sprintf('Coolest battery: %.0f °C', fault(21)), 'FontSize', 14, 'Color', ink);
title('At the warning, the coolest battery is the dangerous one', 'FontSize', 22, 'Color', ink);
subtitle('Simulated. The AI warns at 0 s, then the check-up finds the cause.', 'FontSize', 15, 'Color', grey);
xlabel('Seconds since the warning');  ylabel('Cell temperature (°C)');
xlim([-20 190]);  ylim([28 52]);  xticks(0:30:150);
set(ax, 'FontSize', 14, 'Box', 'off', 'YGrid', 'on', 'GridColor', [.85 .85 .85], 'GridAlpha', 1, ...
    'XColor', [.4 .4 .4], 'YColor', [.4 .4 .4], 'TickLength', [0 0], 'Layer', 'bottom');
exportgraphics(f, fullfile(fileparts(mfilename('fullpath')), '..', 'figures', '4_checkup.png'), 'Resolution', 150);
end
