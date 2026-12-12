function load_scenario(which, P)
% Puts one ride into the workspace so the Simulink model can run it.
%   load_scenario(7)   or   load_scenario('condition_high_temperature_gradient')
%   load_scenario(S)   a ride built elsewhere, such as trip_scenario
%   load_scenario(S, P)   with changed scooter constants
if isstruct(which)
    S = which;
else
    S = scooter_scenarios();
    if ~isnumeric(which), which = find(strcmp({S.name}, which)); end
    S = S(which);
end
if nargin < 2, P = scooter_params(); end
if isempty(S.T0), S.T0 = S.amb(1); end
for f = ["v" "a" "grade" "amb" "cool" "fault"]
    assignin('base', "in_" + f, [S.t, S.(f)]);
end
assignin('base', 'P', P);
assignin('base', 'RIDE', rmfield(S, intersect(fieldnames(S), {'t','v','a','grade','amb','cool','fault','s'})));
fprintf('Loaded: %s\n', S.label);
end
