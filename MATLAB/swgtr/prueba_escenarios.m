%% prueba_escenarios.m - Prueba rápida (unos minutos) de escenarios_ciudad.m en una ciudad pequeña
% Usa pocos chips y pocas repeticiones; solo sirve para comprobar que todo corre.
clear; clc; close all;
aqui = fileparts(mfilename('fullpath'));  base = fileparts(aqui);
addpath(aqui, fullfile(base, 'GTR-master', 'demo_GTR'), ...
        fullfile(base, 'GTR-master', 'demo_GTR', 'tensor_toolbox_2.6'));
dirSal = fullfile(base, 'resultados', 'escenarios_prueba');
if ~exist(dirSal, 'dir'), mkdir(dirSal); end
P.CIUDAD = 'pereira';  P.ARCHIVO = fullfile(base, 'datos', 'pereira_s2_2018_2019.tif');
P.CH = 32;  P.MIN_ETIQ = 0.05;  P.EXIGIR_5 = false;  P.MAX_CHIPS = 150;
P.U = 32;  P.ALPHA = 2;  P.WIN = [9 9];  P.N_CLASE = 300;  P.LAMBDA = 1e-3;  P.NEG = 1;  P.SEMILLA = 1;
P.BLOQUE = 9;  P.K = 5;  P.BUFFER = 3;
P.INCERT = 'suave';  P.TAU = [];  P.PCT_TAU = 0.20;  P.FRACS = 0:0.1:0.5;  P.REPS = 3;
P.ECV_CON_CENSO = true;  P.FIGURA = true;
escenarios_ciudad(P, dirSal);
disp('PRUEBA OK');
