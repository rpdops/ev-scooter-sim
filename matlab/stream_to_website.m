function stream_to_website(ride, startAt, speed)
% Runs the Simulink scooter model and shows it live on the website.
% On the website, choose MATLAB at the top.
%
%   stream_to_website                    city ride
%   stream_to_website('short')           one cell fails at 240 s
%   stream_to_website('short', 225)      skip to 225 s: the AI warns at 272 s
%   stream_to_website('short', 225, 2)   and play 2x faster
%
% Rides: city, short, critical, heat, worn, fast, empty, downhill
% Stop early: press Stop in the Simulink window, or Ctrl+C.
%
% It asks for the server key once. To use a server on this laptop instead:
%   setenv('EV_SERVER', 'http://127.0.0.1:8000')
if nargin < 1, ride = 'city'; end
if nargin < 2, startAt = 0; end
if nargin < 3, speed = 1; end

ids = {'city','downhill','empty','fast','heat','critical','short','worn'};   % same order as scooter_scenarios
k = find(strcmp(ids, ride));
if isempty(k), error('There is no ride called "%s". Choose from: %s', ride, strjoin(ids, ', ')); end

%% Server
if isempty(getenv('EV_SERVER')), setenv('EV_SERVER', 'https://voltra-server.onrender.com'); end
server = getenv('EV_SERVER');
if startsWith(server, 'https') && isempty(getenv('EV_KEY'))
    setenv('EV_KEY', strtrim(input('Server key (INGEST_KEY on Render): ', 's')));
    if usejava('desktop'), clc; end       % do not leave the key on screen
end
fprintf('Waking the server (up to a minute) ...\n');
webread([server '/health'], weboptions('Timeout', 90));

%% Model
m = 'scooter_model';
load_scenario(k);
label = evalin('base', 'RIDE.label');
% A temporary block that hands each second's readings to send() below.
send('start');
setappdata(0, 'stream_send', @(u) send(u, label, startAt, speed));
sender = [m '/Send to website'];
wasOpen = bdIsLoaded(m);
load_system(m);
tidy = onCleanup(@() cleanUp(m, wasOpen));
at = get_param([m '/To Workspace'], 'Position');
add_block('simulink/User-Defined Functions/Interpreted MATLAB Function', sender, ...
    'MATLABFcn', 'feval(getappdata(0,''stream_send''),u)', 'OutputDimensions', '1', 'SampleTime', '1', ...
    'Position', at + [0 70 60 70], 'BackgroundColor', 'cyan');
add_block('simulink/Sinks/Terminator', [m '/End'], 'Position', at + [100 70 100 70]);
add_line(m, 'CSV columns/1', 'Send to website/1', 'autorouting', 'on');
add_line(m, 'Send to website/1', 'End/1');
if usejava('desktop'), open_system(m); open_system([m '/Scope']); end

fprintf('Streaming "%s" from %d s. Open the website and choose MATLAB.\n', label, startAt);
sim(m);
fprintf('Finished: %d readings sent.\n', send('count'));
end

function out = send(u, label, startAt, speed)
% u = the 9 CSV columns, once a second. Must not be a nested function: MATLAB
% would then never run the clean-up above.
persistent fails sent last next
out = 0;
if ischar(u)
    if strcmp(u, 'start'), fails = 0;  sent = 0;  last = '';  next = tic; end
    out = sent;
    return
end
if u(1) < startAt, return; end            % run the first part as fast as possible
[ok, reply] = push_telemetry(min(100, u(9)), u(2), u(3), u(4), u(5), u(6), u(7), u(8), ...
    struct('t', u(1), 'ride', label));
if ok
    fails = 0;  sent = sent + 1;
    fprintf('t=%3d s  %5.1f C  %+.3f C/s  risk %3.0f%%', u(1), u(5), u(7), 100*reply.risk_probability);
    if ~strcmp(reply.status, last), fprintf('   <-- %s', upper(reply.status)); end
    fprintf('\n');
    last = reply.status;
else
    fails = fails + 1;
    if fails >= 3
        fails = 0;
        fprintf(2, 'The server is not answering, so the ride was stopped.\n');
        set_param('scooter_model', 'SimulationCommand', 'stop');
    end
end
pause(max(0.01, 1/speed - toc(next)));    % keep real time
next = tic;
end

function cleanUp(m, wasOpen)
% Puts the model back as it was. Nothing is saved.
if isappdata(0, 'stream_send'), rmappdata(0, 'stream_send'); end
if ~bdIsLoaded(m), return; end
if ~wasOpen && ~usejava('desktop'), close_system(m, 0); return; end
delete_line(m, 'CSV columns/1', 'Send to website/1');
delete_line(m, 'Send to website/1', 'End/1');
delete_block([m '/Send to website']);
delete_block([m '/End']);
set_param(m, 'Dirty', 'off');
end
