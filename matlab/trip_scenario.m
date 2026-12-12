function [S, P] = trip_scenario(trip, soc0, T0)
% Turns a trip picked on the website into a ride for scooter_model.
%   trip  km, speed (km/h), city (stop at junctions), passenger,
%         ambient (C), profile ([km along the road, height m] rows), start, end
%   soc0  charge at the start, 0-1        T0  cell temperature at the start, C
% S has the usual ride fields, plus s: metres ridden at each second.
vMax = trip.speed / 3.6;              % m/s
total = trip.km * 1000;               % m
up = 1.0;  down = 1.5;                % pull-away and braking [m/s^2] (assumed)
if trip.city
    gap = 1200;  wait = 15;           % a junction or signal every 1.2 km, 15 s stop (assumed)
    stops = gap:gap:total - 300;
else
    wait = 0;  stops = [];
end
stops(end+1) = total;

% Ride it second by second: speed up to vMax, brake in time for the next stop.
n = ceil(total / vMax * 1.5 + numel(stops) * (wait + 30)) + 60;
v = zeros(n, 1);  s = zeros(n, 1);
k = 1;  next = 1;  waited = 0;
while next <= numel(stops) && k < n
    d = stops(next) - s(k);
    if d < 0.5                                    % at a stop
        s(k) = stops(next);  v(k) = 0;
        if next == numel(stops), break; end
        waited = waited + 1;
        if waited < wait, s(k+1) = s(k); k = k + 1; continue; end
        next = next + 1;  waited = 0;
        d = stops(next) - s(k);
    end
    want = min(vMax, sqrt(2 * down * d));         % the speed that can still stop in d
    vk = min(want, v(k) + up);
    vk = max(vk, min(0.5, d));                    % creep the last metres
    v(k+1) = vk;
    s(k+1) = min(stops(next), s(k) + (v(k) + vk) / 2);
    k = k + 1;
end
v = v(1:k);  s = s(1:k);
t = (0:k-1)';

% Slope from the height profile, at each point of the ride
grade = zeros(k, 1);
pr = trip.profile;
if size(pr, 1) >= 2
    x = pr(:,1) * 1000;  h = pr(:,2);
    slope = diff(h) ./ max(diff(x), 1);
    mid = (x(1:end-1) + x(2:end)) / 2;
    if isscalar(mid), grade(:) = slope;
    else, grade = interp1(mid, slope, s, 'linear', 'extrap');
    end
    grade = max(-0.15, min(0.15, grade));
end

z = zeros(k, 1);
S = struct('name', 'website_trip', 'label', sprintf('%s to %s', trip.start, trip.end), ...
    't', t, 'v', v, 'a', [0; diff(v)], 'grade', grade, 'amb', z + trip.ambient, ...
    'cool', z + 1, 'fault', z, 'soc0', soc0, 'T0', T0, 'Rmult', 1, 's', s);
P = scooter_params();
if trip.passenger, P.m = P.m + 70; end     % a second rider (assumed 70 kg)
end
