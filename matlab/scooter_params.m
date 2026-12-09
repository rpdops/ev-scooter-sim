function P = scooter_params()
% All constants for the EV scooter, in one place.
% The pack layout follows a published Ola S1 Pro teardown (batterydesign.net).
% Values marked "assumed" are engineering estimates: be ready to say so.

%% Scooter and road
P.m          = 200;     % scooter + rider [kg] (about 125 + 75, assumed)
P.g          = 9.81;    % gravity [m/s^2]
P.Crr        = 0.015;   % tyre rolling resistance (assumed)
P.CdA        = 0.50;    % drag area, upright rider [m^2] (assumed)
P.rho        = 1.15;    % air density, warm day [kg/m^3]
P.rotInertia = 1.05;    % extra inertia of the wheels and motor (assumed)
P.etaDrive   = 0.85;    % battery to wheel efficiency (assumed)
P.etaRegen   = 0.40;    % share of braking energy recovered (assumed)
P.Paux       = 60;      % lights, display, controller [W] (assumed)
P.Pmax       = 8500;    % battery discharge limit [W] (assumed)
P.Pregen     = -1500;   % battery regen limit [W] (assumed)

%% Battery pack: 14S16P = 224 cells
P.Ns = 14;  P.Np = 16;
P.Ah = 4.8;                               % one cell [Ah]
P.packWh = 14 * 16 * 4.8 * 3.7;           % about 3.98 kWh
P.socGrid = [0    .05  .10  .20  .30  .40  .50  .60  .70  .80  .90  1.0  1.05];
P.ocvGrid = [3.00 3.30 3.42 3.52 3.58 3.63 3.69 3.79 3.89 3.99 4.08 4.20 4.35]; % [V]
P.Rcell  = 0.030;       % cell internal resistance [ohm] (assumed)

%% Cell thermal model
P.mCell  = 0.070;       % cell mass [kg]
P.cp     = 1000;        % specific heat [J/(kg K)]
P.hA     = 8 * 0.0053;  % convection x cell surface [W/K]

%% The bench pack (hardware) is 4S1P: 4 of the 224 cells
P.benchCells = 4;

%% Alert limits (same as the backend)
P.Twarn = 45;  P.Tcrit = 60;  P.Vmin = 3.0;  P.Vmax = 4.2;
P.gradAlert = 0.10;     % rate-of-rise alert [degC/s], above every ride without a fault
end
