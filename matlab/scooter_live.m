function scooter_live(ride, startAt, soc)
% One command for the website's Ola S1 Pro view: stream and ride together.
% While no trip is waiting it plays one of the 8 fixed conditions, over and
% over, in real time. Press Start ride on the Trip page and it switches to
% that road within 2 s, rides it 20x faster, then goes back to the condition.
%
%   scooter_live                condition 1 between trips, trips start at 80%
%   scooter_live(7)             condition 7 (internal short) between trips
%   scooter_live('short', 225)  from 225 s: the AI warns about 55 s in
%   scooter_live('heat')        by short name, as in stream_to_website
%   scooter_live(7, 0, 55)      and trips start at 55% charge
%
% The trip charge carries over from one trip to the next; the fixed
% condition has its own charge and does not use it up. Stop with Ctrl+C.
if nargin < 1 || isempty(ride), ride = 1; end
if nargin < 2, startAt = 0; end
if nargin < 3, soc = 80; end
READY = ' · Trip ready';   % the website reads this: Start ride stays on

ids = {'city','downhill','empty','fast','heat','critical','short','worn'};
C = scooter_scenarios();
if isnumeric(ride), k = ride;
else, k = find(strcmpi(ids, ride) | strcmpi({C.name}, ride));
end
if ~isscalar(k) || k < 1 || k > numel(ids) || k ~= round(k)
    error('Choose a condition from 1 to 8, or one of: %s', strjoin(ids, ', '));
end

server = connect_server();
T = 30;  done = [];
fprintf(['\nOn the website choose Ola S1 Pro. Between trips it plays "%s".\n' ...
    'For a road: Trip, pick From and To, press Start ride. Ctrl+C here to stop.\n\n'], C(k).label);
next = [];
while true
    if isempty(next)
        % No trip yet: play the condition, and watch for one.
        load_scenario(k);
        label = [evalin('base', 'RIDE.label') READY];
        out = stream_model(label, startAt, 1, [], struct('server', server, 'done', done));
        next = out.next;
        if isempty(next), fprintf('The condition ride ended: playing it again.\n\n'); end
        continue
    end
    % A trip is waiting: ride it.
    tr = next;  next = [];
    done(end+1) = tr.id; %#ok<AGROW>
    if isempty(tr.profile), tr.profile = zeros(0, 2); end
    [S, Pt] = trip_scenario(tr, soc / 100, T);
    fprintf('Trip %d: %s, %.1f km at %g km/h.\n', tr.id, S.label, tr.km, tr.speed);
    load_scenario(S, Pt);
    out = stream_model(S.label, 0, 20, struct('id', tr.id, 's', S.s, 'v', S.v), ...
        struct('server', server, 'done', done));
    if ~isempty(out.reply)
        soc = out.reply.soc;  T = out.reply.temperature;
    end
    if ~isempty(out.next)
        next = out.next;        % a newer trip replaced this one
    elseif out.stopped
        fprintf('Trip stopped. Charge now %.0f%%. Back to the condition.\n\n', soc);
    else
        try
            webwrite(sprintf('%s/api/trip/done?id=%d&empty=%s', server, tr.id, mat2str(out.empty)), '', ...
                weboptions('Timeout', 15, 'HeaderFields', {'X-API-Key', getenv('EV_KEY')}));
        catch err
            fprintf(2, 'Could not mark the trip done: %s\n', err.message);
        end
        if out.empty, fprintf('The battery ran out before the end.\n\n');
        else, fprintf('Arrived. Charge now %.0f%%. Back to the condition.\n\n', soc);
        end
    end
    if soc < 5, soc = 80; fprintf('Charge was nearly empty: recharged to 80%% for the next trip.\n'); end
end
end
