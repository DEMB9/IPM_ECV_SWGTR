%% correr_revoto.m - Escenarios con revoto (los encuestados se suman al SWGTR) por ciudad
% Requiere que correr_escenarios.m ya haya dejado <ciudad>_escenarios.mat en resultados/escenarios_todos/.
% Parámetros iguales a correr_escenarios.m, más las fracciones y repeticiones del revoto.
clc; close all;  % sin clear: respeta setappdata
aqui = fileparts(mfilename('fullpath'));  base = fileparts(aqui);
addpath(aqui, fullfile(base, 'GTR-master', 'demo_GTR'), ...
        fullfile(base, 'GTR-master', 'demo_GTR', 'tensor_toolbox_2.6'));
dirSal = fullfile(base, 'resultados', 'escenarios_todos');
% Lista de ciudades: se puede fijar antes de correr con setappdata(0, 'REVOTO_CIUDADES', {...})
% para repartir las ciudades entre varias ventanas de MATLAB.
CIUDADES = {'medellin', 'cali', 'barranquilla', 'cartagena', 'cucuta', 'valledupar', ...
            'villavicencio', 'santa_marta', 'popayan', 'pereira', 'bogota'};
if isappdata(0, 'REVOTO_CIUDADES'), CIUDADES = getappdata(0, 'REVOTO_CIUDADES'); rmappdata(0, 'REVOTO_CIUDADES'); end
P.CH = 32;  P.MIN_ETIQ = 0.05;  P.EXIGIR_5 = false;  P.MAX_CHIPS = inf;
P.U = 32;  P.ALPHA = 2;  P.WIN = [9 9];  P.N_CLASE = 300;  P.LAMBDA = 1e-3;  P.NEG = 1;  P.SEMILLA = 1;
P.BLOQUE = 9;  P.K = 5;  P.BUFFER = 3;
P.FRACS_RV = [0.1 0.2 0.3 0.4 0.5];  % el IDW (Solo ECV) en todas: da la curva para invertir
P.FRACS_SW = [0.1 0.2 0.3];          % ECV + SWGTR solo aquí (es lo costoso)
P.SOLO_AZAR = true;                  % solo Azar_SW y Azar_IDW (misma muestra en ambos)
P.REPS_RV  = 2;
for c = 1:numel(CIUDADES)
    Pc = P;  Pc.CIUDAD = CIUDADES{c};
    Pc.ARCHIVO = fullfile(base, 'datos', [Pc.CIUDAD '_s2_2018_2019.tif']);
    t0 = tic;
    try
        revoto_ciudad(Pc, dirSal);
    catch ME
        warning('%s omitida: %s', Pc.CIUDAD, ME.message);
    end
    fprintf('%s: %.1f min\n', Pc.CIUDAD, toc(t0) / 60);
end
