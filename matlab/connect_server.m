function server = connect_server()
% Points MATLAB at the website's server and wakes it. Asks for the key once.
% To use a server on this laptop instead, first run:
%   setenv('EV_SERVER', 'http://127.0.0.1:8000')
if isempty(getenv('EV_SERVER')), setenv('EV_SERVER', 'https://voltra-server.onrender.com'); end
server = getenv('EV_SERVER');
if startsWith(server, 'https') && isempty(getenv('EV_KEY'))
    setenv('EV_KEY', strtrim(input('Server key (INGEST_KEY on Render): ', 's')));
    if usejava('desktop'), clc; end       % do not leave the key on screen
end
fprintf('Waking the server (up to a minute) ...\n');
h = webread([server '/health'], weboptions('Timeout', 90));
if isfield(h, 'model'), fprintf('Server AI: %s\n', h.model);
else, fprintf(2, 'Server AI: the old one. Redeploy the server on Render.\n');
end
end
