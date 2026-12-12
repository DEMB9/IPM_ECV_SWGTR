%% correr_escenarios.m - Los tres escenarios de muestreo en las 12 ciudades
%   1. Solo SWGTR : el modelo predice toda la ciudad; no hay trabajo de campo.
%   2. Híbrido    : el SWGTR predice todo y se encuestan los chips más inciertos.
%   3. Solo ECV   : se encuestan los mismos k chips, pero al azar, y el resto se completa por IDW.
% Para cada ciudad llama a escenarios_ciudad.m (validación cruzada espacial por bloques: cada
% chip se predice con GTR que no vieron su bloque ni el anillo de chips que lo rodea).
% Cada ciudad se guarda apenas termina; si una falla, las demás siguen.
%
% Salidas en resultados/escenarios_todos/:
%   <ciudad>_curvas.csv / .png, <ciudad>_resumen_tau.csv, <ciudad>_lista_campo.csv / .kml,
%   <ciudad>_escenarios.mat          (lo mismo que escenarios_muestreo.m, por ciudad)
%   escenarios_curvas_ciudades.csv   las curvas de todas las ciudades en una tabla
%   escenarios_resumen_ciudades.csv  los tres escenarios con el umbral, una fila por ciudad y escenario
%   estado_escenarios.csv            qué ciudades terminaron y el error de las que no
clear; clc; close all;
aqui = fileparts(mfilename('fullpath'));  base = fileparts(aqui);
addpath(aqui, fullfile(base, 'GTR-master', 'demo_GTR'), ...
        fullfile(base, 'GTR-master', 'demo_GTR', 'tensor_toolbox_2.6'));
dirSal = fullfile(base, 'resultados', 'escenarios_todos');
if ~exist(dirSal, 'dir'), mkdir(dirSal); end

%% Parámetros (los mismos para todas las ciudades)
CIUDADES = {'bogota', 'medellin', 'cali', 'barranquilla', 'cartagena', 'cucuta', ...
            'bucaramanga', 'valledupar', 'villavicencio', 'santa_marta', 'popayan', 'pereira'};
SUFIJO   = '_s2_2018_2019';   % imágenes de 4 bandas ('_s2b10_2018_2019' para las de 10)
% Chips y modelo: iguales a la corrida de correr_ciudades.m con todos los chips
P.CH        = 32;      % 32 px x 10 m = 320 m
P.MIN_ETIQ  = 0.05;
P.EXIGIR_5  = false;   % en campo no se sabe de antemano qué niveles tiene un chip
P.MAX_CHIPS = inf;     % p. ej. 300 para una prueba rápida
P.U         = 32;
P.ALPHA     = 2;
P.WIN       = [9 9];
P.N_CLASE   = 300;
P.LAMBDA    = 1e-3;
P.NEG       = 1;
P.SEMILLA   = 1;
% Validación cruzada espacial: con chips de 320 m, bloques de 9 x 9 chips (unos 2.9 km) y un
% anillo de 3 chips (unos 960 m), la misma geometría que tenía escenarios_muestreo.m con
% chips de 960 m (bloques de 3 x 3 y anillo de 1)
P.BLOQUE    = 9;
P.K         = 5;
P.BUFFER    = 3;
% Escenarios
P.INCERT    = 'suave'; % 'suave' (la mejor en comparar_incertidumbre.m), '1-n' o 'paper'
P.TAU       = [];      % [] = umbral tal que se encueste la fracción P.PCT_TAU de chips
P.PCT_TAU   = 0.20;
P.FRACS     = 0:0.05:0.5;
P.REPS      = 30;
P.ECV_CON_CENSO = true;
P.FIGURA    = true;
REHACER     = true;    % false = salta las ciudades que ya tienen <ciudad>_escenarios.mat

%% Ciudades
estado = struct('ciudad', {}, 'estado', {}, 'mensaje', {}, 'minutos', {});
for c = 1:numel(CIUDADES)
    Pc = P;  Pc.CIUDAD = CIUDADES{c};
    Pc.ARCHIVO = fullfile(base, 'datos', [Pc.CIUDAD SUFIJO '.tif']);
    if ~REHACER && isfile(fullfile(dirSal, [Pc.CIUDAD '_escenarios.mat']))
        fprintf('%s ya tiene escenarios: se salta.\n', Pc.CIUDAD);  continue
    end
    fprintf('\n########## %s (%d/%d) ##########\n', upper(Pc.CIUDAD), c, numel(CIUDADES));
    t0 = tic;
    try
        escenarios_ciudad(Pc, dirSal);
        estado(end+1) = struct('ciudad', Pc.CIUDAD, 'estado', 'ok', 'mensaje', '', ...
            'minutos', toc(t0)/60); %#ok<SAGROW>
    catch ME
        warning('%s omitida: %s', Pc.CIUDAD, ME.message);
        estado(end+1) = struct('ciudad', Pc.CIUDAD, 'estado', 'error', 'mensaje', ME.message, ...
            'minutos', toc(t0)/60); %#ok<SAGROW>
    end
    writetable(struct2table(estado, 'AsArray', true), fullfile(dirSal, 'estado_escenarios.csv'));
    close all;
end

%% Tablas conjuntas (con todas las ciudades que tengan resultados en la carpeta)
Tc = {};  Tr = {};
for c = 1:numel(CIUDADES)
    fc = fullfile(dirSal, [CIUDADES{c} '_curvas.csv']);
    fr = fullfile(dirSal, [CIUDADES{c} '_resumen_tau.csv']);
    if isfile(fc)
        t = readtable(fc, 'TextType', 'char');  t.ciudad = repmat(CIUDADES(c), height(t), 1);
        Tc{end+1} = t; %#ok<SAGROW>
    end
    if isfile(fr)
        t = readtable(fr, 'TextType', 'char');  t.ciudad = repmat(CIUDADES(c), height(t), 1);
        Tr{end+1} = t; %#ok<SAGROW>
    end
end
if ~isempty(Tc), writetable(vertcat(Tc{:}), fullfile(dirSal, 'escenarios_curvas_ciudades.csv')); end
if ~isempty(Tr)
    R = vertcat(Tr{:});
    writetable(R, fullfile(dirSal, 'escenarios_resumen_ciudades.csv'));
    disp(R(:, {'ciudad', 'escenario', 'pct_chips', 'OA', 'AA', 'KI', 'MAE'}));
end
fprintf('\nResultados en %s\n', dirSal);
