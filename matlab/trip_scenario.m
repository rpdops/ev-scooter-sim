function [S, P] = trip_scenario(trip, soc0, T0, o)
% Turns a trip picked on the website into a ride for scooter_model.
%   trip  km, speed (km/h), city (stop at junctions), passenger,
%         ambient (C), profile ([km along the road, height m] rows), start, end
%   soc0  charge at the start, 0-1        T0  cell temperature at the start, C
%   o     optional, to carry on part-way (scooter_live):
%           s0, v0  metres already ridden, and speed now (m/s)
%           cap     top speed, km/h (the rider slows down after a warning)
%           park    true: brake to a stop and stay parked (after critical)
%           C, tc   a fixed condition whose battery rides this road: its air,
%                   cooling, worn cells and fault, at condition second tc
%           t0      trip seconds already ridden
% S has the usual ride fields, plus s: metres ridden at each second.
if nargin < 4, o = struct(); end
d0 = struct('s0', 0, 'v0', 0, 'cap', inf, 'park', false, 'C', [], 'tc', 0, 't0', 0);
for f = fieldnames(d0)'
    if ~isfield(o, f{1}), o.(f{1}) = d0.(f{1}); end
end
vMax = min(trip.speed, o.cap) / 3.6;  % m/s
total = trip.km * 1000;               % m
up = 1.0;  down = 1.5;                % pull-away and braking [m/s^2] (assumed)
PARK = 120;                           % s parked after pulling over, then the trip ends

if o.park
    % Pull over: brake to a stop, then stand still with the load off.
    n = ceil(o.v0 / down) + PARK;
    v = max(0, o.v0 - down * (0:n-1)');
    s = min(total, o.s0 + [0; cumsum((v(1:end-1) + v(2:end)) / 2)]);
    k = n;
else
    if trip.city
        gap = 1200;  wait = 15;       % a junction or signal every 1.2 km, 15 s stop (assumed)
        stops = gap:gap:total - 300;
    else
        wait = 0;  stops = [];
    end
    stops = [stops(stops > o.s0 + 0.5), total];

    % Ride it second by second: speed up to vMax, brake in time for the next stop.
    n = ceil((total - o.s0) / vMax * 1.5 + numel(stops) * (wait + 30)) + 60;
    v = zeros(n, 1);  s = zeros(n, 1);
    v(1) = o.v0;  s(1) = o.s0;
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
        vk = min(v(k) + up, max(want, v(k) - down));  % above the new top speed: brake to it
        vk = max(vk, min(0.5, d));                    % creep the last metres
        v(k+1) = vk;
        s(k+1) = min(stops(next), s(k) + (v(k) + vk) / 2);
        k = k + 1;
    end
    v = v(1:k);  s = s(1:k);
end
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
if o.park, grade(:) = 0; end                      % parked: no climbing
S = struct('name', 'website_trip', 'label', sprintf('%s to %s', trip.start, trip.end), ...
    't', t, 'v', v, 'a', [0; diff(v)], 'grade', grade, 'amb', z + trip.ambient, ...
    'cool', z + 1, 'fault', z, 'soc0', soc0, 'T0', T0, 'Rmult', 1, 's', s);
if ~isempty(o.C)
    % The condition's battery on this road: its air, cooling, cells and fault.
    C = o.C;
    S.amb = z + C.amb(end);  S.cool = z + C.cool(end);  S.Rmult = C.Rmult;
    S.fault = interp1(C.t, C.fault, min(C.t(end), o.tc + o.t0 + t));
    S.label = [S.label ' · ' C.label];
end
% The website reads these endings to show what the rider did.
if o.park, S.label = [S.label ' · pulled over'];
elseif o.cap < trip.speed, S.label = [S.label ' · slowed'];
end
P = scooter_params();
if trip.passenger, P.m = P.m + 70; end     % a second rider (assumed 70 kg)
end
