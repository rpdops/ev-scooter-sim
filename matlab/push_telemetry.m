function ok = push_telemetry(soc, voltage, current, power, cellTemp, ambTemp, gradient, heat)
% Sends one sample to the backend. Server on another laptop? In MATLAB first run:
%   setenv('EV_SERVER', 'http://192.168.x.x:8000')
host = getenv('EV_SERVER');
if isempty(host), host = 'http://127.0.0.1:8000'; end
body = struct('soc', soc, 'voltage', voltage, 'current', current, 'power', power, ...
    'cell_temperature', cellTemp, 'ambient_temperature', ambTemp, ...
    'temperature_gradient', gradient, 'heat_generation', heat);
ok = true;
try
    webwrite([host '/api/ingest'], body, weboptions('MediaType', 'application/json', 'Timeout', 5));
catch err
    ok = false;
    fprintf(2, 'Send failed: %s\n', err.message);
end
end
