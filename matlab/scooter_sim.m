function [T9, X] = scooter_sim(S, P)
% Simulates one ride. T9 = the 9 CSV columns (4-cell bench pack view).
% X = extra full-scooter signals.
if nargin < 2, P = scooter_params(); end
t = S.t;  n = numel(t);  dt = t(2) - t(1);

% 1. Road forces -> battery power
F = P.Crr*P.m*P.g*cos(S.grade).*(S.v > 0.1) + P.m*P.g*sin(S.grade) ...
    + 0.5*P.rho*P.CdA*S.v.^2 + P.rotInertia*P.m*S.a;
Pw = F .* S.v;
Pb = Pw / P.etaDrive;
Pb(Pw < 0) = Pw(Pw < 0) * P.etaRegen;
wanted = Pb;
Pb = min(P.Pmax, max(P.Pregen, Pb)) + P.Paux;
if any(wanted > P.Pmax)
    error('%s asks for %.0f W, above the %.0f W limit.', S.name, max(wanted), P.Pmax);
end

% 2. Battery and 3. heat, one step at a time
[I, V, Q, T, dT, soc] = deal(zeros(n, 1));
soc(1) = S.soc0;
if isempty(S.T0), T(1) = S.amb(1); else, T(1) = S.T0; end
pCell = Pb / (P.Ns * P.Np);
for k = 1:n
    R   = P.Rcell * S.Rmult * (1 + 0.4*max(0, (0.15 - soc(k))/0.15));
    ocv = interp1(P.socGrid, P.ocvGrid, soc(k));
    I(k) = (ocv - sqrt(max(0, ocv^2 - 4*R*pCell(k)))) / (2*R);
    V(k) = ocv - I(k)*R;
    Q(k) = I(k)^2 * R;                               % normal heat, one cell
    dT(k) = (Q(k) + S.fault(k) - P.hA*S.cool(k)*(T(k) - S.amb(k))) / (P.mCell*P.cp);
    if k < n
        T(k+1)   = T(k) + dT(k)*dt;                  % hottest cell
        soc(k+1) = min(1.05, max(0, soc(k) - I(k)*dt/3600/P.Ah));
    end
end

nb = P.benchCells;
% heat_generation_W is what the hardware can work out (I^2 R). A hidden fault is
% not in it: the only sign of a fault is the temperature.
T9 = table(t, V*nb, I, V.*I*nb, T, S.amb, dT, Q*nb, min(100, soc*100), ...
    'VariableNames', {'time_s','voltage_V','current_A','power_W','cell_temperature_C', ...
    'ambient_temperature_C','temperature_gradient_C','heat_generation_W','SOC_percent'});

km = cumtrapz(t, S.v)/1000;
X = table(t, S.v*3.6, Pb, V*P.Ns, I*P.Np, km, cumtrapz(t, Pb)/3600, ...
    'VariableNames', {'time_s','speed_kmh','pack_power_W','pack_voltage_V','pack_current_A','distance_km','energy_Wh'});
end
