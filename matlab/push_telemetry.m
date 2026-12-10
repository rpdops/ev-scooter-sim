function ok = push_telemetry(soc, voltage, current, power, cellTemp, ambTemp, gradient, heat)
% Sends one sample to the backend. Server on another laptop? In MATLAB first run:
%   setenv('EV_SERVER', 'http://192.168.x.x:8000')
% Online server with a key? Also run:
%   setenv('EV_KEY', 'your key')
host = getenv('EV_SERVER');
if isempty(host), host = 'http://127.0.0.1:8000'; end
body = struct('soc', soc, 'voltage', voltage, 'current', current, 'power', power, ...
    'cell_temperature', cellTemp, 'ambient_temperature', ambTemp, ...
    'temperature_gradient', gradient, 'heat_generation', heat);
ok = true;
try
    webwrite([host '/api/ingest'], body, weboptions('MediaType', 'application/json', 'Timeout', 5, ...
        'HeaderFields', {'X-API-Key', getenv('EV_KEY')}));
catch err
    ok = false;
    fprintf(2, 'Send failed: %s\n', err.message);
end
end
