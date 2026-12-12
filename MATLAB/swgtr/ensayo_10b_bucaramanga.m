%% ensayo_10b_bucaramanga.m - Organiza las imágenes de 10 bandas y corre el SWGTR solo en Bucaramanga
% 1. Descomprime GEE_tesis_10b-*.zip (descargado de Google Drive) y deja los 12
%    <ciudad>_s2b10_2018_2019.tif directamente en datos/, junto a los de 4 bandas.
% 2. Corre correr_ciudades.m (que ya apunta a las de 10 bandas) solo con Bucaramanga.
%    Resultados en resultados/todos_los_chips_10b/ (los de 4 bandas siguen en todos_los_chips/).
% 3. Compara con la corrida de 4 bandas de Bucaramanga (Cuadro 7 del paper).
aqui = fileparts(mfilename('fullpath'));  base = fileparts(aqui);
dirDatos = fullfile(base, 'datos');

%% 1. Organizar las imágenes de 10 bandas
z = dir(fullfile(dirDatos, 'GEE_tesis_10b*.zip'));
faltan = isempty(dir(fullfile(dirDatos, '*_s2b10_2018_2019.tif')));
if faltan && ~isempty(z)
    fprintf('Descomprimiendo %s ...\n', z(end).name);
    tmp = fullfile(dirDatos, 'tmp_10b');
    unzip(fullfile(dirDatos, z(end).name), tmp);
    t = dir(fullfile(tmp, '**', '*_s2b10_2018_2019.tif'));
    for k = 1:numel(t)
        movefile(fullfile(t(k).folder, t(k).name), fullfile(dirDatos, t(k).name));
    end
    rmdir(tmp, 's');
end
t = dir(fullfile(dirDatos, '*_s2b10_2018_2019.tif'));
fprintf('Imágenes de 10 bandas en datos/: %d\n', numel(t));
for k = 1:numel(t), fprintf('  %-40s %6.1f MB\n', t(k).name, t(k).bytes / 1e6); end

%% 2. SWGTR con 10 bandas, solo Bucaramanga
setappdata(0, 'SWGTR_SOLO', {'bucaramanga'});
run(fullfile(fileparts(mfilename('fullpath')), 'correr_ciudades.m'));   % hace clear: no usar variables de arriba

%% 3. Comparación con 4 bandas
base = fileparts(fileparts(which('ensayo_10b_bucaramanga')));
f4 = fullfile(base, 'resultados', 'todos_los_chips', 'metricas_por_ciudad.csv');
f10 = fullfile(base, 'resultados', 'todos_los_chips_10b', 'metricas_por_ciudad.csv');
if isfile(f4) && isfile(f10)
    T4 = readtable(f4, 'TextType', 'char');  T10 = readtable(f10, 'TextType', 'char');
    T4 = T4(strcmp(T4.ciudad, 'bucaramanga'), :);  T10 = T10(strcmp(T10.ciudad, 'bucaramanga'), :);
    fprintf('\n===== Bucaramanga: 4 bandas vs 10 bandas =====\n');
    disp(T4);  disp(T10);
end
