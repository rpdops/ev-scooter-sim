function build_scooter_model()
% Builds scooter_model.slx from scratch. Run again any time to rebuild it.
m = 'scooter_model';
here = fileparts(mfilename('fullpath'));
if bdIsLoaded(m), close_system(m, 0); end
new_system(m);
set_param(m, 'Solver', 'ode1', 'FixedStep', '1', 'StartTime', '0', 'StopTime', '600', 'SolverType', 'Fixed-step', ...
    'ReturnWorkspaceOutputs', 'on', 'ReturnWorkspaceOutputsName', 'out', ...
    'InitFcn', 'if ~exist(''RIDE'',''var''), load_scenario(1); end');

%% Inputs
in = {'v','Speed'; 'a','Acceleration'; 'grade','Road slope'; 'amb','Air temp'; 'cool','Airflow'; 'fault','Fault heat'};
for k = 1:6
    add_block('simulink/Sources/From Workspace', [m '/' in{k,2}], 'VariableName', ['in_' in{k,1}], ...
        'SampleTime', '1', 'Interpolate', 'off', 'OutputAfterFinalValue', 'Holding final value');
end

%% Subsystems
roadLoad([m '/Scooter and road'], {'v','a','slope'}, {'P_battery'});
battery([m '/Battery pack'], {'P_battery'}, {'V_bench','I_cell','P_bench','Q_cell','SOC_percent'});
thermal([m '/Cell heat'], {'Q_cell','T_air','airflow','Q_fault'}, {'T_cell','dTdt','Q_bench'});
rangeCalc([m '/Range'], {'P_battery','v','SOC_percent'}, {'Wh_per_km','Range_km'});

%% Outputs
names = {'time_s','voltage_V','current_A','power_W','cell_temperature_C','ambient_temperature_C', ...
    'temperature_gradient_C','heat_generation_W','SOC_percent'};
add_block('simulink/Sources/Clock', [m '/Clock']);
add_block('simulink/Signal Routing/Mux', [m '/CSV columns'], 'Inputs', '9');
add_block('simulink/Sinks/To Workspace', [m '/To Workspace'], 'VariableName', 'sim_out', 'SaveFormat', 'Array');
add_block('simulink/Sinks/Scope', [m '/Scope'], 'NumInputPorts', '4');
for d = {'Wh per km','Range km','Cell temp C'}
    add_block('simulink/Sinks/Display', [m '/' d{1}]);
end

%% Wires
w(m, 'Speed/1','Scooter and road/1');  w(m, 'Acceleration/1','Scooter and road/2');  w(m, 'Road slope/1','Scooter and road/3');
w(m, 'Scooter and road/1','Battery pack/1');
w(m, 'Battery pack/4','Cell heat/1');  w(m, 'Air temp/1','Cell heat/2');  w(m, 'Airflow/1','Cell heat/3');  w(m, 'Fault heat/1','Cell heat/4');
w(m, 'Scooter and road/1','Range/1');  w(m, 'Speed/1','Range/2');  w(m, 'Battery pack/5','Range/3');
w(m, 'Range/1','Wh per km/1');  w(m, 'Range/2','Range km/1');  w(m, 'Cell heat/1','Cell temp C/1');
src = {'Clock/1','Battery pack/1','Battery pack/2','Battery pack/3','Cell heat/1','Air temp/1','Cell heat/2','Cell heat/3','Battery pack/5'};
for k = 1:9, w(m, src{k}, sprintf('CSV columns/%d', k)); end
w(m, 'CSV columns/1','To Workspace/1');
sc = {'Speed/1','Battery pack/5','Cell heat/1','Cell heat/2'};
for k = 1:4, w(m, sc{k}, sprintf('Scope/%d', k)); end
set_param([m '/CSV columns'], 'UserData', names);

%% Tidy layout
for s = {'Scooter and road','Battery pack','Cell heat','Range'}
    Simulink.BlockDiagram.arrangeSystem([m '/' s{1}]);
    p = get_param([m '/' s{1}], 'PortHandles');
    set_param([m '/' s{1}], 'Position', [0 0 160 max(60, 34*max(numel(p.Inport), numel(p.Outport)))]);
end
Simulink.BlockDiagram.arrangeSystem(m);
set_param([m '/Scooter and road'], 'BackgroundColor', 'lightBlue');
set_param([m '/Battery pack'], 'BackgroundColor', 'yellow');
set_param([m '/Cell heat'], 'BackgroundColor', 'orange');
set_param([m '/Range'], 'BackgroundColor', 'green');
save_system(m, fullfile(here, [m '.slx']));
fprintf('Built %s.slx\n', m);
end

%% ---- Scooter and road: forces -> battery power ----
function roadLoad(s, i, o)
sub(s, i, o);
b(s, 'Cos', 'simulink/Math Operations/Trigonometric Function', 'Operator', 'cos');
b(s, 'Sin', 'simulink/Math Operations/Trigonometric Function', 'Operator', 'sin');
gain(s, 'Rolling', 'P.Crr*P.m*P.g');  gain(s, 'Climbing', 'P.m*P.g');
gain(s, 'Air drag', '0.5*P.rho*P.CdA'); gain(s, 'Inertia', 'P.rotInertia*P.m');
b(s, 'Speed squared', 'simulink/Math Operations/Math Function', 'Operator', 'square');
b(s, 'Is moving', 'simulink/Logic and Bit Operations/Compare To Constant', 'const', '0.1', 'relop', '>');
b(s, 'To number', 'simulink/Signal Attributes/Data Type Conversion', 'OutDataTypeStr', 'double');
b(s, 'Rolling on', 'simulink/Math Operations/Product');
b(s, 'Total force', 'simulink/Math Operations/Add', 'Inputs', '++++');
b(s, 'Wheel power', 'simulink/Math Operations/Product');
gain(s, 'Drive loss', '1/P.etaDrive'); gain(s, 'Regen loss', 'P.etaRegen');
b(s, 'Drive or regen', 'simulink/Signal Routing/Switch', 'Criteria', 'u2 >= Threshold', 'Threshold', '0');
b(s, 'Power limits', 'simulink/Discontinuities/Saturation', 'UpperLimit', 'P.Pmax', 'LowerLimit', 'P.Pregen', 'ZeroCross', 'off');
b(s, 'Add lights etc', 'simulink/Math Operations/Bias', 'Bias', 'P.Paux');
w(s, 'slope/1','Cos/1'); w(s, 'slope/1','Sin/1'); w(s, 'Cos/1','Rolling/1'); w(s, 'Sin/1','Climbing/1');
w(s, 'v/1','Speed squared/1'); w(s, 'Speed squared/1','Air drag/1'); w(s, 'a/1','Inertia/1');
w(s, 'v/1','Is moving/1'); w(s, 'Is moving/1','To number/1'); w(s, 'Rolling/1','Rolling on/1'); w(s, 'To number/1','Rolling on/2');
w(s, 'Rolling on/1','Total force/1'); w(s, 'Climbing/1','Total force/2'); w(s, 'Air drag/1','Total force/3'); w(s, 'Inertia/1','Total force/4');
w(s, 'Total force/1','Wheel power/1'); w(s, 'v/1','Wheel power/2');
w(s, 'Wheel power/1','Drive loss/1'); w(s, 'Wheel power/1','Regen loss/1');
w(s, 'Drive loss/1','Drive or regen/1'); w(s, 'Wheel power/1','Drive or regen/2'); w(s, 'Regen loss/1','Drive or regen/3');
w(s, 'Drive or regen/1','Power limits/1'); w(s, 'Power limits/1','Add lights etc/1'); w(s, 'Add lights etc/1','P_battery/1');
end

%% ---- Battery: power -> current, voltage, charge, heat ----
function battery(s, i, o)
sub(s, i, o);
gain(s, 'Per cell', '1/(P.Ns*P.Np)');
b(s, 'Charge state', 'simulink/Continuous/Integrator', 'InitialCondition', 'RIDE.soc0', 'LimitOutput', 'on', 'UpperSaturationLimit', '1.05', 'LowerSaturationLimit', '0', 'ZeroCross', 'off');
gain(s, 'Coulomb count', '-1/(3600*P.Ah)');
b(s, 'OCV table', 'simulink/Lookup Tables/1-D Lookup Table', 'Table', 'P.ocvGrid', 'BreakpointsForDimension1', 'P.socGrid');
b(s, 'Low charge', 'simulink/Math Operations/Add', 'Inputs', '-+');
b(s, 'c15', 'simulink/Sources/Constant', 'Value', '0.15');
b(s, 'Above zero', 'simulink/Discontinuities/Saturation', 'LowerLimit', '0', 'UpperLimit', 'inf', 'ZeroCross', 'off');
gain(s, 'Rise', '0.4/0.15');
b(s, 'One plus', 'simulink/Math Operations/Bias', 'Bias', '1');
gain(s, 'Cell resistance', 'P.Rcell*RIDE.Rmult');
b(s, 'OCV squared', 'simulink/Math Operations/Math Function', 'Operator', 'square');
b(s, 'R x p', 'simulink/Math Operations/Product');
gain(s, 'x4', '4');
b(s, 'Inside root', 'simulink/Math Operations/Add', 'Inputs', '+-');
b(s, 'Not negative', 'simulink/Discontinuities/Saturation', 'LowerLimit', '0', 'UpperLimit', 'inf', 'ZeroCross', 'off');
b(s, 'Root', 'simulink/Math Operations/Sqrt');
b(s, 'Top', 'simulink/Math Operations/Add', 'Inputs', '+-');
gain(s, 'x2', '2');
b(s, 'Current', 'simulink/Math Operations/Divide');
b(s, 'R x I', 'simulink/Math Operations/Product');
b(s, 'Cell volts', 'simulink/Math Operations/Add', 'Inputs', '+-');
gain(s, 'Bench volts', 'P.benchCells');
b(s, 'Bench watts', 'simulink/Math Operations/Product');
b(s, 'Cell heat', 'simulink/Math Operations/Product', 'Inputs', '2');
gain(s, 'Percent', '100');
b(s, 'Max 100', 'simulink/Discontinuities/Saturation', 'LowerLimit', '0', 'UpperLimit', '100', 'ZeroCross', 'off');
w(s, 'P_battery/1','Per cell/1');
w(s, 'Charge state/1','OCV table/1'); w(s, 'Charge state/1','Low charge/1'); w(s, 'c15/1','Low charge/2');
w(s, 'Low charge/1','Above zero/1'); w(s, 'Above zero/1','Rise/1'); w(s, 'Rise/1','One plus/1'); w(s, 'One plus/1','Cell resistance/1');
w(s, 'OCV table/1','OCV squared/1'); w(s, 'Cell resistance/1','R x p/1'); w(s, 'Per cell/1','R x p/2'); w(s, 'R x p/1','x4/1');
w(s, 'OCV squared/1','Inside root/1'); w(s, 'x4/1','Inside root/2'); w(s, 'Inside root/1','Not negative/1'); w(s, 'Not negative/1','Root/1');
w(s, 'OCV table/1','Top/1'); w(s, 'Root/1','Top/2'); w(s, 'Cell resistance/1','x2/1'); w(s, 'Top/1','Current/1'); w(s, 'x2/1','Current/2');
w(s, 'Current/1','Coulomb count/1'); w(s, 'Coulomb count/1','Charge state/1');
w(s, 'Cell resistance/1','R x I/1'); w(s, 'Current/1','R x I/2'); w(s, 'OCV table/1','Cell volts/1'); w(s, 'R x I/1','Cell volts/2');
w(s, 'Cell volts/1','Bench volts/1'); w(s, 'Bench volts/1','Bench watts/1'); w(s, 'Current/1','Bench watts/2');
w(s, 'R x I/1','Cell heat/1'); w(s, 'Current/1','Cell heat/2');
w(s, 'Charge state/1','Percent/1'); w(s, 'Percent/1','Max 100/1');
w(s, 'Bench volts/1','V_bench/1'); w(s, 'Current/1','I_cell/1'); w(s, 'Bench watts/1','P_bench/1'); w(s, 'Cell heat/1','Q_cell/1'); w(s, 'Max 100/1','SOC_percent/1');
end

%% ---- Cell heat: heat in minus heat out -> temperature ----
function thermal(s, i, o)
sub(s, i, o);
b(s, 'Hotter than air', 'simulink/Math Operations/Add', 'Inputs', '+-');
gain(s, 'Convection', 'P.hA');
b(s, 'Heat out', 'simulink/Math Operations/Product');
b(s, 'Net heat', 'simulink/Math Operations/Add', 'Inputs', '++-');
gain(s, 'Heat capacity', '1/(P.mCell*P.cp)');
b(s, 'Temperature', 'simulink/Continuous/Integrator', 'InitialCondition', 'RIDE.T0');
gain(s, 'Four cells', 'P.benchCells');
b(s, 'Bench heat', 'simulink/Math Operations/Add', 'Inputs', '++');
w(s, 'Temperature/1','Hotter than air/1'); w(s, 'T_air/1','Hotter than air/2'); w(s, 'Hotter than air/1','Convection/1');
w(s, 'Convection/1','Heat out/1'); w(s, 'airflow/1','Heat out/2');
w(s, 'Q_cell/1','Net heat/1'); w(s, 'Q_fault/1','Net heat/2'); w(s, 'Heat out/1','Net heat/3');
w(s, 'Net heat/1','Heat capacity/1'); w(s, 'Heat capacity/1','Temperature/1');
w(s, 'Q_cell/1','Four cells/1'); w(s, 'Four cells/1','Bench heat/1'); w(s, 'Q_fault/1','Bench heat/2');
w(s, 'Temperature/1','T_cell/1'); w(s, 'Heat capacity/1','dTdt/1'); w(s, 'Bench heat/1','Q_bench/1');
end

%% ---- Range: energy used so far -> km left ----
function rangeCalc(s, i, o)
sub(s, i, o);
b(s, 'Energy J', 'simulink/Continuous/Integrator');  b(s, 'Distance m', 'simulink/Continuous/Integrator', 'InitialCondition', '1');
gain(s, 'To Wh', '1/3600'); gain(s, 'To km', '1/1000');
b(s, 'Wh over km', 'simulink/Math Operations/Divide');
b(s, 'At least 1', 'simulink/Discontinuities/Saturation', 'LowerLimit', '1', 'UpperLimit', 'inf', 'ZeroCross', 'off');
gain(s, 'Wh left', 'P.packWh/100');
b(s, 'km left', 'simulink/Math Operations/Divide');
w(s, 'P_battery/1','Energy J/1'); w(s, 'v/1','Distance m/1'); w(s, 'Energy J/1','To Wh/1'); w(s, 'Distance m/1','To km/1');
w(s, 'To Wh/1','Wh over km/1'); w(s, 'To km/1','Wh over km/2'); w(s, 'Wh over km/1','Wh_per_km/1');
w(s, 'Wh over km/1','At least 1/1'); w(s, 'SOC_percent/1','Wh left/1'); w(s, 'Wh left/1','km left/1'); w(s, 'At least 1/1','km left/2'); w(s, 'km left/1','Range_km/1');
end

%% ---- small helpers ----
function sub(s, inNames, outNames)
add_block('built-in/Subsystem', s);
for k = 1:numel(inNames),  add_block('built-in/Inport',  [s '/' inNames{k}]);  end
for k = 1:numel(outNames), add_block('built-in/Outport', [s '/' outNames{k}]); end
end
function b(s, name, lib, varargin), add_block(lib, [s '/' name], varargin{:}); end
function gain(s, name, k), add_block('simulink/Math Operations/Gain', [s '/' name], 'Gain', k); end
function w(s, from, to), add_line(s, from, to, 'autorouting', 'on'); end
