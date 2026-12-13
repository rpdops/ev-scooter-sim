function ride_from_website(soc)
% MATLAB becomes the scooter. Pick From and To on the website's Trip page
% and press Start: this rides that route in the Simulink model, 20x faster
% than real time, and the website shows the battery live as it goes.
%
%   ride_from_website        start with an 80% charge
%   ride_from_website(55)    start with 55%
%
% The charge carries over from one trip to the next. Stop with Ctrl+C.
if nargin < 1, soc = 80; end
speed = 20;                           % 20x faster than real time
server = connect_server();
opts = weboptions('Timeout', 15);
P = scooter_params();
amb = 30;  T = amb;  done = [];  tick = 0;
fprintf(['\nThe scooter is on, %.0f%% charge. On the website: choose Ola S1 Pro at the top,\n' ...
    'then Trip, pick From and To, and press Start ride. Ctrl+C here to stop.\n\n'], soc);
while true
    try
        tr = webread([server '/api/trip'], opts);
    catch err
        fprintf(2, 'Could not ask for a trip: %s\n', err.message);
        tr = struct();
    end
    if isfield(tr, 'id') && strcmp(tr.status, 'waiting') && ~ismember(tr.id, done)
        done(end+1) = tr.id; %#ok<AGROW>
        if isempty(tr.profile), tr.profile = zeros(0, 2); end
        [S, Pt] = trip_scenario(tr, soc / 100, T);
        fprintf('Trip %d: %s, %.1f km at %g km/h. %s\n', tr.id, S.label, tr.km, tr.speed, ...
            ternary(tr.city, 'City, with stops.', 'Open road.'));
        load_scenario(S, Pt);
        out = stream_model(S.label, 0, speed, struct('id', tr.id, 's', S.s, 'v', S.v));
        if ~isempty(out.reply)
            soc = out.reply.soc;  T = out.reply.temperature;  amb = out.reply.ambient_temperature;
        end
        if out.stopped
            fprintf('Stopped. Charge now %.0f%%.\n\n', soc);
        else
            try
                webwrite(sprintf('%s/api/trip/done?id=%d&empty=%s', server, tr.id, mat2str(out.empty)), '', weboptions('Timeout', 15, ...
                    'HeaderFields', {'X-API-Key', getenv('EV_KEY')}));
            catch err
                fprintf(2, 'Could not mark the trip done: %s\n', err.message);
            end
            if out.empty, fprintf('The battery ran out before the end.\n\n');
            else, fprintf('Arrived. Charge now %.0f%%. Waiting for the next trip.\n\n', soc);
            end
        end
        continue
    end
    % Parked: no current, the cells cool towards the air.
    T = T + (amb - T) * 0.03;
    cellV = interp1(P.socGrid, P.ocvGrid, soc / 100);
    push_telemetry(soc, P.benchCells * cellV, 0, 0, T, amb, 0, 0, ...
        struct('t', tick, 'ride', 'Parked, waiting for a trip'));
    tick = tick + 2;
    pause(2);
end
end

function x = ternary(c, a, b)
if c, x = a; else, x = b; end
end
