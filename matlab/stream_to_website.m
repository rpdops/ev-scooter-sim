function stream_to_website(ride, startAt, speed)
% Runs the Simulink scooter model and shows it live on the website.
% On the website, choose Ola S1 Pro at the top. For a road picked on the Trip page, use ride_from_website.
%
%   stream_to_website                    a menu: pick one of the 8 conditions
%   stream_to_website(7)                 condition 7, by number
%   stream_to_website('short')           by short name
%   stream_to_website('condition_high_temperature_gradient')   by CSV name
%   stream_to_website('short', 225)      skip to 225 s: the AI warns at 272 s
%   stream_to_website('short', 225, 2)   and play 2x faster
%   stream_to_website('list')            only show the 8 conditions
%
% Stop early: press Stop in the Simulink window, or Ctrl+C.
%
% It asks for the server key once. To use a server on this laptop instead:
%   setenv('EV_SERVER', 'http://127.0.0.1:8000')
if nargin < 2, startAt = 0; end
if nargin < 3, speed = 1; end

% Same order as scooter_scenarios. Each short name stands for one condition CSV.
ids = {'city','downhill','empty','fast','heat','critical','short','worn'};
S = scooter_scenarios();
if nargin < 1 || isempty(ride)
    showRides(ids, S);
    if ~usejava('desktop'), ride = 1; fprintf('No window, so using 1.\n');
    else
        ride = input('Which one? Type 1-8 (Enter = 1): ');
        if isempty(ride), ride = 1; end
        if nargin < 2
            startAt = input('Start at which second? (Enter = 0, 225 is good for 7): ');
            if isempty(startAt), startAt = 0; end
        end
    end
elseif strcmpi(ride, 'list')
    showRides(ids, S);
    return
end
if isnumeric(ride), k = ride;
else, k = find(strcmpi(ids, ride) | strcmpi({S.name}, ride));
end
if ~isscalar(k) || k < 1 || k > numel(ids) || k ~= round(k)
    showRides(ids, S);
    error('Choose a number from 1 to 8, or one of the names above.');
end
fprintf('Ride %d: %s (%s)\n', k, S(k).label, S(k).name);

connect_server();
load_scenario(k);
label = evalin('base', 'RIDE.label');
fprintf('Streaming "%s" from %d s. On the website, choose Ola S1 Pro.\nThis plays a fixed ride. To ride a road from the Trip page, run ride_from_website instead.\n', label, startAt);
out = stream_model(label, startAt, speed, []);
fprintf('Finished: %d readings sent.\n', out.sent);
end

function showRides(ids, S)
fprintf('\n  #  name      condition CSV                         ride\n');
for i = 1:numel(ids)
    fprintf('  %d  %-8s  %-36s %s\n', i, ids{i}, S(i).name, S(i).label);
end
fprintf('\n');
end
