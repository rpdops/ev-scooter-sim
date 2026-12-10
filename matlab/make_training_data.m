function make_training_data()
% Makes the rides that train and test the AI model, in ../data/training.
%   normal.csv       150 varied healthy rides, for training
%   test_normal.csv   60 more healthy rides the AI never sees, to count false alarms
%   test_fault.csv    60 rides where one cell starts to fail, to measure early warning
out = fullfile(fileparts(mfilename('fullpath')), '..', 'data', 'training');
if ~isfolder(out), mkdir(out); end
rng(36);
writetable(rides(150, false), fullfile(out, 'normal.csv'));
writetable(rides(60, false), fullfile(out, 'test_normal.csv'));
writetable(rides(60, true), fullfile(out, 'test_fault.csv'));
end

function all = rides(count, faulty)
P = scooter_params();
base = scooter_scenarios();
t = base(1).t;  n = numel(t);
all = cell(count, 1);
k = 0;
while k < count
    S = base(1);
    S.v = speed(t);
    S.a = [0; diff(S.v)];
    S.grade = 0.04 * rand * sin(2*pi*t/(150 + 500*rand) + 2*pi*rand);   % gentle hills
    S.amb = zeros(n, 1) + 15 + 27*rand;                                 % 15 to 42 C
    S.cool = zeros(n, 1) + 0.4 + 0.6*rand;
    S.soc0 = 0.25 + 0.70*rand;
    S.T0 = S.amb(1) + 6*rand;
    S.Rmult = 1 + 0.4*rand;                                             % new to slightly worn
    S.fault = zeros(n, 1);
    start = NaN;
    if faulty
        start = 150 + round(150*rand);
        S.fault = min(8 + 12*rand, max(0, (0.03 + 0.12*rand) * (t - start)));
    end
    try
        T9 = scooter_sim(S, P);
    catch
        continue                                                        % asked for too much power: try another
    end
    k = k + 1;
    T9.ride = repmat(k, n, 1);
    T9.fault_starts_s = repmat(start, n, 1);
    all{k} = T9;
end
all = vertcat(all{:});
end

function v = speed(t)
if rand < 0.35                               % steady ride
    v = min((8 + 47*rand)/3.6, 0.8*t);
    return
end
v = zeros(size(t));                          % stop and go
target = 0;  hold = 0;
for k = 2:numel(t)
    if hold <= 0
        if target > 0 && rand < 0.4, target = 0;  hold = 5 + 30*rand;
        else, target = (15 + 45*rand)/3.6;        hold = 20 + 70*rand;
        end
    end
    hold = hold - 1;
    v(k) = v(k-1) + min(1.0, max(-1.2, target - v(k-1)));
end
end
