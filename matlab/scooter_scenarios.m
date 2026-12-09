function S = scooter_scenarios()
% The 8 rides. Each is 600 s at 1 Hz. Names match the old CSV names.
t = (0:600)';

S = add([], t, 'condition_normal_ideal_zone', 'City ride, 27 C day');
S(1).v = urban(t);            S(1).amb(:) = 27;  S(1).soc0 = 0.80;

S = add(S, t, 'condition_overvoltage_regen', 'Full battery, long downhill');
S(2).v = ramp(t, 13.9, 1.0);  S(2).grade(:) = -0.10;  S(2).soc0 = 1.00;

S = add(S, t, 'condition_undervoltage_discharge', 'Almost empty, steep climb');
S(3).v = ramp(t, 11, 1.0);    S(3).grade(:) = 0.08;  S(3).soc0 = 0.16;

S = add(S, t, 'condition_active_cooling_zone', 'Fast cruise, 34 C day');
S(4).v = ramp(t, 19.5, 0.8);  S(4).amb(:) = 34;  S(4).soc0 = 0.80;

S = add(S, t, 'condition_throttling_stress_zone', 'Long climb in 42 C heat');
S(5).v = ramp(t, 13, 1.0);    S(5).grade(:) = 0.08;  S(5).amb(:) = 42;
S(5).cool(:) = 0.15;          S(5).soc0 = 0.70;  S(5).Rmult = 1.5;

S = add(S, t, 'condition_critical_threshold', 'Sun-parked, worn pack, blocked airflow');
S(6).v = ramp(t, 13, 1.0);    S(6).grade(:) = 0.08;  S(6).amb(:) = 44;  S(6).T0 = 50;
S(6).cool(:) = 0.15;          S(6).soc0 = 0.70;  S(6).Rmult = 2.4;

S = add(S, t, 'condition_high_temperature_gradient', 'Internal short develops in one cell');
S(7).v = ramp(t, 12.5, 1.0);  S(7).amb(:) = 32;  S(7).soc0 = 0.80;
S(7).fault = min(12, max(0, 0.08*(t - 240)));   % extra heat in that cell [W]

S = add(S, t, 'condition_high_heat_generation', 'Worn pack, hard climb');
S(8).v = ramp(t, 13, 1.0);    S(8).grade(:) = 0.08;  S(8).amb(:) = 30;
S(8).soc0 = 0.80;             S(8).Rmult = 2.2;

for k = 1:numel(S)            % acceleration follows from speed
    S(k).a = [0; diff(S(k).v)];
end
end

function S = add(S, t, name, label)
z = zeros(size(t));
s = struct('name', name, 'label', label, 't', t, 'v', z, 'a', z, 'grade', z, ...
    'amb', z + 30, 'cool', z + 1, 'fault', z, 'soc0', 0.8, 'T0', [], 'Rmult', 1);
S = [S, s];
end

function v = ramp(t, vEnd, acc)          % smooth pull-away, then hold [m/s]
v = min(vEnd, acc * t);
end

function v = urban(t)                    % stop-go, 0 to 45 km/h every 90 s
v = interp1([0 12 50 62 90], [0 12.5 12.5 0 0], mod(t, 90));
end
