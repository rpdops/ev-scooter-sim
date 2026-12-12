function [ok, reply] = push_batch(readings)
% Sends several readings at once, on the website's MATLAB channel.
% readings: a struct array, one element per second of the ride, with the
% fields push_telemetry sends. Used when a ride plays faster than real time.
host = getenv('EV_SERVER');
if isempty(host), host = 'http://127.0.0.1:8000'; end
[readings.source] = deal('matlab');
ok = true;  reply = [];
try
    reply = webwrite([host '/api/ingest/batch'], struct('readings', {num2cell(readings)}), ...
        weboptions('MediaType', 'application/json', 'Timeout', 10, ...
        'HeaderFields', {'X-API-Key', getenv('EV_KEY')}));
catch err
    ok = false;
    fprintf(2, 'Send failed: %s\n', err.message);
end
end
