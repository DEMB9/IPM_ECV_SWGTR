%% correr_ciudades.m - SWGTR por ciudad, con referencias y transferencia entre ciudades
% Para cada GeoTIFF datos/<ciudad><SUFIJO>.tif (bandas espectrales + nivel 1..5 al final,
% exportado con gee_ciudades_v3.js):
%   chips -> partición 72.8/16.8/10.4 -> SWGTR (un GTR por chip de entrenamiento + voto
%   espacial) y tres referencias: IDW sin imagen, un GTR global y la clase mayoritaria
%   -> métricas en los chips de prueba -> mapa georreferenciado de toda la ciudad.
% Al final, la transferencia: el GTR global de cada ciudad evaluado en las demás.
%
% Requiere GTR-master/demo_GTR (trr_train, trr_test y tensor_toolbox_2.6). Solo MATLAB base.
%
% Cómo se guardan los resultados (versión que corre todas las ciudades):
%   - Cada ciudad se guarda apenas termina (modelo, métricas, figura y mapas). Si una ciudad
%     falla o se interrumpe la corrida, las que ya terminaron quedan guardadas.
%   - metricas_por_ciudad.csv ACUMULA: las filas de las ciudades de esta corrida reemplazan
%     a las anteriores de esas mismas ciudades y las demás se conservan, siempre que se hayan
%     corrido con los mismos parámetros (columna 'config'). Así puedes correr una sola ciudad
%     sin borrar las otras.
%   - La transferencia usa TODOS los modelo_<ciudad>.mat de resultados/ con la misma config,
%     no solo los de esta corrida.
%   - estado_corrida.csv dice qué ciudades terminaron y por qué fallaron las demás.
%
% Salidas en resultados/:
%   metricas_por_ciudad.csv            una fila por ciudad y método
%   transferencia_AA.csv / _KI.csv     fila = ciudad de entrenamiento, columna = de prueba
%   estado_corrida.csv                 ciudad, estado (ok / error), mensaje y duración
%   resultados.mat                     las tablas y los parámetros
%   modelo_<ciudad>.mat                modelos, partición y chips de prueba
%   chip_<ciudad>.png                  un chip de prueba: RGB, verdad, SWGTR, incertidumbre
%   mapas/<ciudad>_pred|verdad|incert|particion.tif   (+ .tfw y .prj para abrir en QGIS)
clear; clc; close all;

aqui = fileparts(mfilename('fullpath'));                       % esta carpeta (swgtr)
base = fileparts(aqui);                                         % carpeta MATLAB
addpath(aqui, fullfile(base, 'GTR-master', 'demo_GTR'), ...
        fullfile(base, 'GTR-master', 'demo_GTR', 'tensor_toolbox_2.6'));
dirDatos = fullfile(base, 'datos');
% Subcarpeta de resultados: así la corrida con todos los chips no sobrescribe los modelos y
% mapas de la corrida con solo los chips de 5 niveles (que quedan en resultados/).
% VERSIÓN DE LAS IMÁGENES
%   4 bandas  (B2 B3 B4 B8):                SUFIJO = '_s2_2018_2019';    SUBCARPETA = 'todos_los_chips'
%   10 bandas (+ B5 B6 B7 B8A B11 B12):      SUFIJO = '_s2b10_2018_2019'; SUBCARPETA = 'todos_los_chips_10b'
% (las de 10 bandas salen de ciudades/gee_ciudades_v4_10bandas.js)
SUFIJO     = '_s2_2018_2019';      % corrida principal del paper (4 bandas)
SUBCARPETA = 'todos_los_chips';    % '' = directamente en resultados/; para 10 bandas ver arriba
dirSal   = fullfile(base, 'resultados', SUBCARPETA);
if ~exist(fullfile(dirSal, 'mapas'), 'dir'), mkdir(fullfile(dirSal, 'mapas')); end

%% Parámetros (los mismos para todas las ciudades)
P.CIUDADES  = {'bogota', 'medellin', 'cali', 'barranquilla', 'cartagena', 'cucuta', ...
               'bucaramanga', 'valledupar', 'villavicencio', 'santa_marta', 'popayan', 'pereira'};
               % las 12 ciudades del estudio (gee_ciudades_v3.js); {} = todos los .tif de datos/
P.EXCLUIR   = {};      % ciudades a saltar, p. ej. {'barbosa'} o los '_am' {'bogota_am'}
P.CH        = 32;      % lado del chip: 32 px x 10 m = 320 m (el paper usa ~960 m)
P.MIN_ETIQ  = 0.05;    % fracción mínima de píxeles con nivel para usar el chip
P.EXIGIR_5  = false;   % true = solo chips con los 5 niveles (como el paper); false = todos los chips
P.MIN_CHIPS = 20;      % mínimo de chips válidos para correr una ciudad
P.MAX_CHIPS = inf;     % tope de chips por ciudad (p. ej. 60 para una prueba rápida)
P.U         = 32;      % vecinos que votan (paper: 32)
P.ALPHA     = 2;       % exponente de la distancia inversa (paper: 2)
P.WIN       = [9 9];   % ventana alrededor de cada píxel
P.N_CLASE   = 300;     % píxeles por nivel para cada GTR local
P.N_GLOBAL  = 3000;    % píxeles por nivel para el GTR global
P.LAMBDA    = 1e-3;    % penalización ridge del GTR
P.NEG       = 1;       % coeficientes espaciales no negativos (opción neg de trr_train)
P.SEMILLA   = 1;       % semilla de la partición de chips
P.MAPA      = true;    % predecir todos los chips y exportar los mapas
P.REHACER   = true;    % false = salta las ciudades que ya tienen modelo con esta config

% Firma de la configuración: solo se mezclan resultados con la misma firma
P.SUFIJO = SUFIJO;
P.CONFIG = sprintf('CH%d_E5%d_U%d_A%g_W%dx%d_NC%d_NG%d_L%g_MAX%g_S%d%s', P.CH, P.EXIGIR_5, ...
    P.U, P.ALPHA, P.WIN(1), P.WIN(2), P.N_CLASE, P.N_GLOBAL, P.LAMBDA, P.MAX_CHIPS, P.SEMILLA, SUFIJO);
fprintf('Configuración: %s\n', P.CONFIG);

%% Ciudades a correr
if isempty(P.CIUDADES)
    a = dir(fullfile(dirDatos, ['*' SUFIJO '.tif']));
    if isempty(a), error('No hay archivos *%s.tif en %s', SUFIJO, dirDatos); end
    P.CIUDADES = erase({a.name}, [SUFIJO '.tif']);
end
% Earth Engine parte las exportaciones grandes en varios archivos
% (<ciudad>_s2_2018_2019-0000000000-0000000000.tif): hay que unirlos antes.
partidos = dir(fullfile(dirDatos, ['*' SUFIJO '-*.tif']));
if ~isempty(partidos)
    warning(['Hay GeoTIFF partidos por Earth Engine (%s, ...). No se procesan: únelos en ' ...
        'QGIS (Ráster > Miscelánea > Combinar) y guárdalos como <ciudad>%s.tif.'], ...
        partidos(1).name, SUFIJO);
end
P.CIUDADES = setdiff(P.CIUDADES, P.EXCLUIR, 'stable');
fprintf('Ciudades (%d): %s\n', numel(P.CIUDADES), strjoin(P.CIUDADES, ', '));

%% Cada ciudad: se procesa y se guarda apenas termina
archCSV = fullfile(dirSal, 'metricas_por_ciudad.csv');
estado = struct('ciudad', {}, 'estado', {}, 'mensaje', {}, 'minutos', {});
for c = 1:numel(P.CIUDADES)
    ciudad = P.CIUDADES{c};
    fprintf('\n===== %s (%d/%d) =====\n', upper(ciudad), c, numel(P.CIUDADES));
    archMod = fullfile(dirSal, ['modelo_' ciudad '.mat']);
    if ~P.REHACER && misma_config(archMod, P.CONFIG)
        fprintf('Ya tiene modelo con esta configuración: se salta (P.REHACER = false).\n');
        estado(end+1) = struct('ciudad', ciudad, 'estado', 'saltada', ...
            'mensaje', 'modelo existente con la misma config', 'minutos', 0); %#ok<SAGROW>
        continue
    end
    t0 = tic;
    try
        f = procesar_ciudad(ciudad, fullfile(dirDatos, [ciudad SUFIJO '.tif']), P, dirSal);
        guardar_metricas(archCSV, f, P.CONFIG);
        estado(end+1) = struct('ciudad', ciudad, 'estado', 'ok', 'mensaje', '', ...
            'minutos', toc(t0)/60); %#ok<SAGROW>
    catch ME
        warning('%s omitida: %s', ciudad, ME.message);
        estado(end+1) = struct('ciudad', ciudad, 'estado', 'error', ...
            'mensaje', ME.message, 'minutos', toc(t0)/60); %#ok<SAGROW>
    end
    close all;
    writetable(struct2table(estado, 'AsArray', true), fullfile(dirSal, 'estado_corrida.csv'));
end

fprintf('\n===== Estado de la corrida =====\n');
disp(struct2table(estado, 'AsArray', true));

%% Tabla de métricas (todas las ciudades con esta configuración)
if ~isfile(archCSV), error('Ninguna ciudad terminó.'); end
T = leer_csv(archCSV);
T = T(strcmp(T.config, P.CONFIG), :);
disp(T(:, {'ciudad', 'metodo', 'OA', 'AA', 'KI', 'ABC', 'MAE'}));

%% Transferencia: GTR global de la ciudad i (fila) evaluado en los chips de prueba de j (columna)
% Usa todos los modelo_<ciudad>.mat con esta configuración, no solo los de esta corrida.
% El SWGTR no se transfiere: sus pesos dependen de distancias dentro de una misma ciudad.
a = dir(fullfile(dirSal, 'modelo_*.mat'));
Mg = {};  te = {};  nombres = {};
for k = 1:numel(a)
    S = load(fullfile(dirSal, a(k).name), 'ciudad', 'Mg', 'test', 'config');
    if ~isfield(S, 'config') || ~strcmp(S.config, P.CONFIG), continue; end
    nombres{end+1} = S.ciudad;  Mg{end+1} = S.Mg;  te{end+1} = S.test; %#ok<SAGROW>
end
n = numel(nombres);
if n >= 2
    fprintf('\nTransferencia entre %d ciudades...\n', n);
    AA = nan(n);  KI = nan(n);
    for i = 1:n
        for j = 1:n
            pred = arrayfun(@(ch) gtr_clases({Mg{i}}, ch, P.WIN), te{j}, 'UniformOutput', false);
            m = metricas([te{j}.mask], [pred{:}]);
            AA(i, j) = m.AA;  KI(i, j) = m.KI;
        end
    end
    PR = 100 * (AA - diag(AA)') ./ diag(AA)';      % cambio relativo de AA frente al modelo propio
    TA = array2table(AA, 'RowNames', nombres, 'VariableNames', nombres);
    TK = array2table(KI, 'RowNames', nombres, 'VariableNames', nombres);
    fprintf('\nTransferencia, AA (fila = entrena, columna = prueba):\n');  disp(TA);
    fprintf('Cambio de AA frente al modelo propio de la ciudad de prueba (%%, negativo = pierde):\n');
    disp(array2table(PR, 'RowNames', nombres, 'VariableNames', nombres));
    fprintf('Cambio medio fuera de la diagonal: %.1f %%\n', mean(PR(~eye(n))));
    writetable(TA, fullfile(dirSal, 'transferencia_AA.csv'), 'WriteRowNames', true);
    writetable(TK, fullfile(dirSal, 'transferencia_KI.csv'), 'WriteRowNames', true);
else
    AA = [];  KI = [];  PR = [];
    fprintf('\nTransferencia: se necesitan al menos 2 ciudades con esta configuración.\n');
end
save(fullfile(dirSal, 'resultados.mat'), 'T', 'P', 'AA', 'KI', 'PR', 'nombres', 'estado');
fprintf('\nResultados en %s\n', dirSal);


%% ---------- Funciones locales ----------
function guardar_metricas(archCSV, filas, config)
% Agrega las filas de una ciudad al CSV acumulado. Reemplaza las filas anteriores de la
% misma ciudad y configuración. Si el CSV existente es de una versión anterior (sin la
% columna 'config'), lo guarda como respaldo y empieza uno nuevo.
nueva = struct2table(filas, 'AsArray', true);
nueva.config = repmat({config}, height(nueva), 1);
nueva.fecha  = repmat({char(datetime('now', 'Format', 'yyyy-MM-dd HH:mm'))}, height(nueva), 1);
if isfile(archCSV)
    vieja = leer_csv(archCSV);
    if ~ismember('config', vieja.Properties.VariableNames)
        resp = strrep(archCSV, '.csv', ['_anterior_' char(datetime('now', 'Format', 'yyyyMMdd_HHmm')) '.csv']);
        movefile(archCSV, resp);
        fprintf('CSV de una versión anterior guardado como %s\n', resp);
        T = nueva;
    else
        quitar = strcmp(vieja.ciudad, nueva.ciudad{1}) & strcmp(vieja.config, config);
        T = [vieja(~quitar, :); nueva];
    end
else
    T = nueva;
end
writetable(T, archCSV);
end

function T = leer_csv(archCSV)
% Lee el CSV acumulado dejando las columnas de texto como texto (si no, MATLAB puede
% convertir 'fecha' en datetime y luego no se puede concatenar con las filas nuevas).
opts = detectImportOptions(archCSV);
txt = intersect({'ciudad', 'metodo', 'config', 'fecha'}, opts.VariableNames);
opts = setvartype(opts, txt, 'char');
T = readtable(archCSV, opts);
end

function ok = misma_config(archMod, config)
ok = false;
if ~isfile(archMod), return; end
S = load(archMod, 'config');
ok = isfield(S, 'config') && strcmp(S.config, config);
end
