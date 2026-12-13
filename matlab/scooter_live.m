function scooter_live(ride, startAt)
% One command for the website's Ola S1 Pro view: stream and ride together.
% While no trip is waiting it plays one of the 8 fixed conditions, over and
% over, in real time. Press Start ride on the Trip page and that same battery
% rides the road, 20x faster: the charge, heat, air, cooling, worn cells and
% fault carry straight over from the condition. The rider does what the
% website says:
%   warning   slow down to 25 km/h for the rest of the trip, and work out
%             what would have happened at the planned speed (shown on the map)
%   critical  pull over, stop, stay parked for 2 minutes, and end the trip
% Then it goes back to the condition.
%
%   scooter_live                condition 1
%   scooter_live(7)             condition 7 (internal short)
%   scooter_live('short', 225)  from 225 s: the AI warns about 55 s in
%   scooter_live('heat')        by short name, as in stream_to_website
%
% Stop with Ctrl+C.
if nargin < 1 || isempty(ride), ride = 1; end
if nargin < 2, startAt = 0; end
READY = ' · Trip ready';   % the website reads this: Start ride stays on
SLOW = 25;                 % km/h after a warning

ids = {'city','downhill','empty','fast','heat','critical','short','worn'};
C = scooter_scenarios();
if isnumeric(ride), k = ride;
else, k = find(strcmpi(ids, ride) | strcmpi({C.name}, ride));
end
if ~isscalar(k) || k < 1 || k > numel(ids) || k ~= round(k)
    error('Choose a condition from 1 to 8, or one of: %s', strjoin(ids, ', '));
end
C = C(k);
if isempty(C.T0), C.T0 = C.amb(1); end

server = connect_server();
watch = struct('server', server, 'done', []);
key = weboptions('Timeout', 15, 'HeaderFields', {'X-API-Key', getenv('EV_KEY')});
fprintf(['\nOn the website choose Ola S1 Pro. Between trips it plays "%s".\n' ...
    'For a road: Trip, pick From and To, press Start ride. Ctrl+C here to stop.\n\n'], C.label);
next = [];
while true
    if isempty(next)
        % No trip yet: play the condition, and watch for one.
        load_scenario(k);
        out = stream_model([C.label READY], startAt, 1, [], watch);
        next = out.next;
        if isempty(next), fprintf('The condition ride ended: playing it again.\n\n'); end
        continue
    end

    % A trip is waiting: the condition's battery, as it is now, rides it.
    tr = next;  next = [];
    watch.done(end+1) = tr.id;
    if isempty(tr.profile), tr.profile = zeros(0, 2); end
    at = out.reply;
    if isempty(at)
        at = struct('t', startAt, 'soc', 100 * C.soc0, 'temperature', C.T0, 'status', 'normal');
    end
    soc = at.soc;  T = at.temperature;
    o = struct('C', C, 'tc', at.t, 't0', 0, 's0', 0, 'v0', 0, 'cap', inf, 'park', false);
    react = {'warning', 'critical'};
    switch at.status                       % already warned on the condition ride
        case 'warning',  o.cap = SLOW;  react = {'critical'};
        case 'critical', o.park = true; react = {};
    end
    fprintf('Trip %d: %s to %s, %.1f km at %g km/h, on the "%s" battery: %.0f%%, %.1f C.\n', ...
        tr.id, tr.start, tr.end, tr.km, min(tr.speed, o.cap), C.label, soc, T);
    if o.park, fprintf('The battery is already critical: the scooter does not ride.\n'); end
    alt = '';                              % what the planned speed would have done
    if o.cap < tr.speed && ~o.park, alt = withoutSlowing(tr, soc, T, o); end
    while true
        [S, Pt] = trip_scenario(tr, soc / 100, T, o);
        if ~isempty(alt) && ~o.park, S.label = [S.label ' · ' alt]; end
        load_scenario(S, Pt);
        out = stream_model(S.label, 0, 20, struct('id', tr.id, 's', S.s, 'v', S.v, ...
            't0', o.t0, 'react', {react}), watch);
        if ~isempty(out.reply)
            soc = out.reply.soc;  T = out.reply.temperature;
            o.t0 = out.reply.t + 1;  o.s0 = 1000 * out.reply.km;  o.v0 = out.reply.kmh / 3.6;
        end
        if ~isempty(out.next)
            next = out.next;               % a newer trip replaced this one
            break
        end
        if strcmp(out.reacted, 'warning')
            fprintf('WARNING on the website: "slow down". Riding at %d km/h from %.2f km.\n', SLOW, o.s0 / 1000);
            o.cap = SLOW;  react = {'critical'};
            alt = withoutSlowing(tr, soc, T, o);
            continue
        end
        if strcmp(out.reacted, 'critical')
            fprintf('CRITICAL on the website: "stop the scooter". Pulling over at %.2f km.\n', o.s0 / 1000);
            o.park = true;  react = {};
            continue
        end
        if out.stopped
            fprintf('Trip stopped. Back to the condition.\n\n');
        elseif o.park
            try, webwrite([server '/api/trip/stop'], '', key); catch, end
            fprintf('Stayed pulled over with the battery critical: trip ended at %.2f km.\n\n', o.s0 / 1000);
        else
            try
                webwrite(sprintf('%s/api/trip/done?id=%d&empty=%s', server, tr.id, mat2str(out.empty)), '', key);
            catch err
                fprintf(2, 'Could not mark the trip done: %s\n', err.message);
            end
            if out.empty, fprintf('The battery ran out before the end.\n\n');
            else, fprintf('Arrived with %.0f%% charge. Back to the condition.\n\n', soc);
            end
        end
        break
    end
end
end

function txt = withoutSlowing(tr, soc, T, o)
% The rest of the trip at the planned speed, with no warning obeyed, run in the
% fast plain-MATLAB copy of the model (scooter_sim). For the map: did slowing
% down keep the battery out of critical?
txt = '';
try
    o.cap = inf;  o.park = false;
    [S, P] = trip_scenario(tr, soc / 100, T, o);
    X = scooter_sim(S, P);
    if istable(X), X = X{:, :}; end
    k = find(X(:, 5) >= 60, 1);
    if isempty(k)
        txt = sprintf('else peak %.1f C', max(X(:, 5)));
        fprintf('At the planned %g km/h it would have peaked at %.1f C.\n', tr.speed, max(X(:, 5)));
    else
        txt = sprintf('else 60 C at %.1f km', S.s(k) / 1000);
        fprintf('At the planned %g km/h it would have reached 60 C at %.1f km.\n', tr.speed, S.s(k) / 1000);
    end
catch err
    fprintf(2, 'Could not work out the planned-speed ride: %s\n', err.message);
end
end
