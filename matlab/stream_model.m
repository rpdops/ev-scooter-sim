function out = stream_model(label, startAt, speed, trip)
% Runs scooter_model on the ride now in the workspace (load_scenario) and
% sends every second of it to the website. Used by stream_to_website and
% ride_from_website.
%   startAt  skip to this second
%   speed    1 = real time, 20 = 20x faster (sent 20 readings at a time)
%   trip     [] or a struct: id, s (metres ridden, one per second), v (m/s)
% out: the last reading sent, and whether the website stopped the trip.
m = 'scooter_model';
nSteps = numel(evalin('base', 'in_v(:,1)')) - 1;
sendNow('start', label, startAt, speed, trip);
setappdata(0, 'stream_send', @(u) sendNow(u));
sender = [m '/Send to website'];
wasOpen = bdIsLoaded(m);
load_system(m);
stopWas = get_param(m, 'StopTime');
tidy = onCleanup(@() cleanUp(m, wasOpen, stopWas));
set_param(m, 'StopTime', num2str(nSteps));
at = get_param([m '/To Workspace'], 'Position');
add_block('simulink/User-Defined Functions/Interpreted MATLAB Function', sender, ...
    'MATLABFcn', 'feval(getappdata(0,''stream_send''),u)', 'OutputDimensions', '1', 'SampleTime', '1', ...
    'Position', at + [0 70 60 70], 'BackgroundColor', 'cyan');
add_block('simulink/Sinks/Terminator', [m '/End'], 'Position', at + [100 70 100 70]);
add_line(m, 'CSV columns/1', 'Send to website/1', 'autorouting', 'on');
add_line(m, 'Send to website/1', 'End/1');
if usejava('desktop'), open_system(m); open_system([m '/Scope']); end
sim(m);
out = sendNow('end');
end

function out = sendNow(u, label, startAt, speed, trip)
% u = the 9 CSV columns, once a second. Must not be a nested function: MATLAB
% would then never run the clean-up above.
persistent S
out = 0;                                  % the block needs a number back
if ischar(u)
    if strcmp(u, 'start')
        S = struct('label', label, 'startAt', startAt, 'speed', speed, 'trip', trip, 'fails', 0, ...
            'sent', 0, 'last', '', 'clock', [], 'buf', [], 'reply', [], 'stopped', false, 'empty', false);
    else
        S = flush(S, true);
        out = struct('sent', S.sent, 'reply', S.reply, 'stopped', S.stopped, 'empty', S.empty);
    end
    return
end
if u(1) < S.startAt || S.stopped, return; end     % run the first part as fast as possible
if isempty(S.clock), S.clock = tic; end
r = struct('soc', min(100, u(9)), 'voltage', u(2), 'current', u(3), 'power', u(4), ...
    'cell_temperature', u(5), 'ambient_temperature', u(6), 'temperature_gradient', u(7), ...
    'heat_generation', u(8), 't', u(1), 'ride', S.label);
if ~isempty(S.trip)
    k = min(numel(S.trip.s), u(1) + 1);
    r.trip = S.trip.id;  r.km = S.trip.s(k) / 1000;  r.kmh = 3.6 * S.trip.v(k);
end
if isempty(S.buf), S.buf = r; else, S.buf(end+1) = r; end
if u(9) <= 0.5 && ~isempty(S.trip), S.empty = true; end
if numel(S.buf) >= max(1, round(S.speed)) || S.empty, S = flush(S, false); end
if S.stopped || S.empty
    set_param('scooter_model', 'SimulationCommand', 'stop');
    return
end
% keep time: this reading is due (t - startAt + 1)/speed seconds after the first
pause(max(0.01, (u(1) - S.startAt + 1) / S.speed - toc(S.clock)));
end

function S = flush(S, final)
% Sends the readings waiting in S.buf.
if isempty(S.buf), return; end
[ok, reply] = push_batch(S.buf);
n = numel(S.buf);  b = S.buf(end);  S.buf = [];
if ok
    S.fails = 0;  S.sent = S.sent + n;  S.reply = reply;
    fprintf('t=%5d s  %5.1f C  %+.3f C/s  %3.0f%% charge  risk %3.0f%%', b.t, b.cell_temperature, ...
        b.temperature_gradient, b.soc, 100*reply.risk_probability);
    if isfield(b, 'km'), fprintf('  %6.2f km', b.km); end
    if ~strcmp(reply.status, S.last), fprintf('   <-- %s', upper(reply.status)); end
    fprintf('\n');
    S.last = reply.status;
    if isfield(reply, 'stop') && isequal(reply.stop, true)
        S.stopped = true;
        fprintf('The trip was stopped on the website.\n');
    end
elseif ~final
    S.fails = S.fails + 1;
    if S.fails >= 3
        S.fails = 0;  S.stopped = true;
        fprintf(2, 'The server is not answering, so the ride was stopped.\n');
    end
end
end

function cleanUp(m, wasOpen, stopWas)
% Puts the model back as it was. Nothing is saved.
if isappdata(0, 'stream_send'), rmappdata(0, 'stream_send'); end
if ~bdIsLoaded(m), return; end
if ~wasOpen && ~usejava('desktop'), close_system(m, 0); return; end
delete_line(m, 'CSV columns/1', 'Send to website/1');
delete_line(m, 'Send to website/1', 'End/1');
delete_block([m '/Send to website']);
delete_block([m '/End']);
set_param(m, 'StopTime', stopWas);
set_param(m, 'Dirty', 'off');
end
