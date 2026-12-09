% Runs all 8 rides in Simulink and compares them with scooter_sim.m.
S = scooter_scenarios();  P = scooter_params();
load_system('scooter_model');
fprintf('%-37s %12s %12s %12s\n', 'largest difference in:', 'temp C', 'voltage V', 'SOC %');
worst = 0;
for k = 1:numel(S)
    load_scenario(k);
    out = sim('scooter_model');
    A = scooter_sim(S(k), P);  B = out.sim_out;
    d = max(abs(A{:,:} - B), [], 1);
    worst = max(worst, max(d));
    fprintf('%-37s %12.2e %12.2e %12.2e\n', S(k).name, d(5), d(2), d(9));
end
if worst < 1e-6, fprintf('PASS: Simulink and the script agree (worst %.1e).\n', worst);
else, error('MISMATCH: worst difference %.3g', worst); end
