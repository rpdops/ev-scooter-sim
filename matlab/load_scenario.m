function load_scenario(which)
% Puts one ride into the workspace so the Simulink model can run it.
%   load_scenario(7)   or   load_scenario('condition_high_temperature_gradient')
S = scooter_scenarios();
if ~isnumeric(which), which = find(strcmp({S.name}, which)); end
S = S(which);
if isempty(S.T0), S.T0 = S.amb(1); end
for f = ["v" "a" "grade" "amb" "cool" "fault"]
    assignin('base', "in_" + f, [S.t, S.(f)]);
end
assignin('base', 'P', scooter_params());
assignin('base', 'RIDE', rmfield(S, {'t','v','a','grade','amb','cool','fault'}));
fprintf('Loaded: %s\n', S.label);
end
