% Draws the slide charts into ../figures.
fig = fullfile(fileparts(mfilename('fullpath')), '..', 'figures');
P = scooter_params();  S = scooter_scenarios();
blue = '#257de0';  orange = '#f47230';  ink = '#191919';  grey = '#666666';  red = '#ec4647';
first = @(t, hit) t(find(hit, 1));

%% 1. The main result: dT/dt sees the fault before 60 C does
A = scooter_sim(S(7), P);  t = A.time_s;
tg = first(t, A.temperature_gradient_C >= P.gradAlert);
t60 = first(t, A.cell_temperature_C >= P.Tcrit);
f = newFig(1400, 850);  tl = tiledlayout(f, 2, 1, 'TileSpacing', 'compact');
title(tl, sprintf('The rate-of-rise alert fires %d s before the cell reaches 60 °C', t60 - tg), 'FontSize', 22, 'FontWeight', 'bold', 'Color', ink);
subtitle(tl, 'Simulated internal short in one cell, starting at 240 s', 'FontSize', 15, 'Color', grey);
ax = nexttile; hold on
patch([tg t60 t60 tg], [20 20 85 85], [.93 .95 .98], 'EdgeColor', 'none');
plot(t, A.cell_temperature_C, 'Color', blue, 'LineWidth', 2.5);
yline(P.Tcrit, '--', '60 °C limit', 'Color', red, 'LabelHorizontalAlignment', 'left', 'FontSize', 13, 'LabelColor', ink, 'LineWidth', 1.2);
plot(t60, 60, 'o', 'MarkerSize', 10, 'MarkerFaceColor', red, 'MarkerEdgeColor', 'w');
text(tg+4, 79, sprintf('%d s of extra warning', t60 - tg), 'FontSize', 15, 'FontWeight', 'bold', 'Color', ink);
ylabel('Cell temperature (°C)'); ylim([20 85]); style(ax);
ax = nexttile; hold on
patch([tg t60 t60 tg], [0 0 .2 .2], [.93 .95 .98], 'EdgeColor', 'none');
plot(t, A.temperature_gradient_C, 'Color', blue, 'LineWidth', 2.5);
yline(P.gradAlert, '--', '0.10 °C/s alert', 'Color', red, 'LabelHorizontalAlignment', 'left', 'FontSize', 13, 'LabelColor', ink, 'LineWidth', 1.2);
plot(tg, A.temperature_gradient_C(t == tg), 'o', 'MarkerSize', 10, 'MarkerFaceColor', red, 'MarkerEdgeColor', 'w');
text(tg+8, 0.088, sprintf('alert at %d s, cell only %.0f °C', tg, A.cell_temperature_C(t == tg)), 'FontSize', 14, 'Color', ink);
ylabel('dT/dt (°C per second)'); xlabel('Time (s)'); ylim([0 .2]); style(ax);
linkaxes(findobj(f, 'Type', 'axes'), 'x'); xlim([180 600]);
exportgraphics(f, fullfile(fig, '1_early_warning.png'), 'Resolution', 150);

%% 2. All 8 rides
f = newFig(1700, 850);  tl = tiledlayout(f, 2, 4, 'TileSpacing', 'compact');
title(tl, 'Cell temperature in all 8 rides', 'FontSize', 22, 'FontWeight', 'bold', 'Color', ink);
for k = 1:8
    A = scooter_sim(S(k), P);  ax = nexttile; hold on
    plot(A.time_s, A.cell_temperature_C, 'Color', blue, 'LineWidth', 2.5);
    yline(P.Tcrit, '--', '60 °C', 'Color', red, 'LabelHorizontalAlignment', 'left', 'FontSize', 11, 'LabelColor', ink);
    ylim([20 85]); style(ax); ax.FontSize = 12;
    title(ax, S(k).label, 'FontSize', 13, 'Color', ink);
    if k > 4, xlabel('Time (s)'); end
    if mod(k, 4) == 1, ylabel('Temperature (°C)'); end
end
exportgraphics(f, fullfile(fig, '2_all_rides.png'), 'Resolution', 150);

%% 3. How the lead time changes with the size of the fault
w = [8 10 12 16 20];  lead = nan(size(w));
for k = 1:numel(w)
    X = S(7);  X.fault = min(w(k), max(0, 0.08*(t - 240)));
    A = scooter_sim(X, P);
    a = first(t, A.temperature_gradient_C >= P.gradAlert);  c = first(t, A.cell_temperature_C >= P.Tcrit);
    if ~isempty(a) && ~isempty(c), lead(k) = c - a; end
    fprintf('fault %2d W: dT/dt alert %s s, 60C %s s, lead %g s\n', w(k), num2str(a), num2str(c), lead(k));
end
f = newFig(1100, 650);  ax = axes(f);
h = bar(ax, categorical(string(w) + " W", string(w) + " W"), lead, 0.5, 'FaceColor', blue, 'EdgeColor', 'none');
text(ax, 1:numel(w), lead + 4, string(lead) + " s", 'HorizontalAlignment', 'center', 'FontSize', 15, 'Color', ink);
title(ax, 'Extra warning time for different fault sizes', 'FontSize', 20, 'Color', ink);
ylabel('Seconds before 60 °C'); xlabel('Peak fault heat in the cell'); style(ax); ax.XGrid = 'off'; ylim([0 max(lead)*1.2]);
exportgraphics(f, fullfile(fig, '3_lead_time.png'), 'Resolution', 150);

function f = newFig(wd, ht), f = figure('Visible', 'off', 'Color', 'w', 'Position', [50 50 wd ht], 'Theme', 'light'); end
function style(ax)
set(ax, 'FontSize', 14, 'Box', 'off', 'YGrid', 'on', 'GridColor', [.85 .85 .85], 'GridAlpha', 1, ...
    'XColor', [.4 .4 .4], 'YColor', [.4 .4 .4], 'TickLength', [0 0], 'Layer', 'bottom');
end
