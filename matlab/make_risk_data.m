function make_risk_data()
% Makes the rides that train and test the fire-risk AI, in ../data/training.
%   risk_train.csv   700 rides across every condition, for training
%   risk_test.csv    150 more rides the AI never sees, for the test results
% Unlike make_training_data (healthy rides only), these cover everything the
% 8 conditions show: hot days, sun-parked packs, worn cells, blocked cooling,
% long climbs and downhills, nearly empty and completely full packs, and cell
% faults that start at a random time. The 8 condition rides themselves are
% kept out, so they stay an honest test.
out = fullfile(fileparts(mfilename('fullpath')), '..', 'data', 'training');
if ~isfolder(out), mkdir(out); end
rng(3636);
writetable(rides(700), fullfile(out, 'risk_train.csv'));
writetable(rides(150), fullfile(out, 'risk_test.csv'));
end

function all = rides(count)
P = scooter_params();
base = scooter_scenarios();
t = base(1).t;  n = numel(t);
all = cell(count, 1);
k = 0;
while k < count
    S = base(1);
    S.name = 'training ride';
    S.v = speed(t);
    S.a = [0; diff(S.v)];
    S.grade = slope(t);
    S.amb = zeros(n, 1) + 15 + 31*rand;                    % 15 to 46 C
    if rand < 0.25, S.T0 = S.amb(1) + 14*rand;             % parked in the sun
    else, S.T0 = S.amb(1) + 3*rand;
    end
    if rand < 0.3, S.cool = zeros(n, 1) + 0.1 + 0.4*rand;  % blocked or weak airflow
    else, S.cool = zeros(n, 1) + 0.6 + 0.4*rand;
    end
    if rand < 0.4, S.Rmult = 1.4 + 1.2*rand;               % worn pack
    else, S.Rmult = 1 + 0.4*rand;
    end
    S.soc0 = 0.03 + 0.97*rand;
    if rand < 0.12                                         % full pack, long downhill: regen overcharges it
        S.soc0 = 0.90 + 0.10*rand;
        S.grade = -(0.04 + 0.07*rand) + 0*t;
    end
    S.fault = zeros(n, 1);
    start = NaN;
    if rand < 0.25                                         % one cell starts to fail
        start = 30 + round(420*rand);
        S.fault = min(6 + 14*rand, max(0, (0.03 + 0.12*rand) * (t - start)));
    end
    try
        T9 = scooter_sim(S, P);
    catch
        continue                                           % asked for too much power: try another
    end
    k = k + 1;
    T9.ride = repmat(k, n, 1);
    T9.fault_starts_s = repmat(start, n, 1);
    all{k} = T9;
end
all = vertcat(all{:});
end

function g = slope(t)
r = rand;
if r < 0.15, g = zeros(size(t));                                            % flat
elseif r < 0.55, g = 0.04*rand * sin(2*pi*t/(150 + 500*rand) + 2*pi*rand); % gentle hills
elseif r < 0.85, g = 0.02 + 0.07*rand + 0.01*sin(2*pi*t/200) + 0*t;         % long climb
else, g = -(0.03 + 0.07*rand) + 0*t;                                       % long downhill
end
end

function v = speed(t)
if rand < 0.45                               % steady ride
    v = min((8 + 62*rand)/3.6, (0.6 + 0.6*rand)*t);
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
