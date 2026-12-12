function escribir_csv(ruta, S)
% ESCRIBIR_CSV  Escribe un arreglo de structs (una fila por elemento) como CSV en UTF-8.
% Los campos numéricos van con 8 cifras significativas; los de texto, entre comillas.
% Funciona igual en MATLAB y en Octave (no usa tablas).
campos = fieldnames(S);
fid = fopen(ruta, 'w', 'n', 'UTF-8');
if fid < 0, error('no se pudo abrir %s para escribir', ruta); end
fprintf(fid, '%s\n', strjoin(campos', ','));
for i = 1:numel(S)
    celdas = cell(1, numel(campos));
    for j = 1:numel(campos)
        v = S(i).(campos{j});
        if ischar(v)
            celdas{j} = ['"' strrep(v, '"', '""') '"'];
        elseif isempty(v) || (isscalar(v) && isnan(v))
            celdas{j} = '';
        elseif islogical(v) || v == round(v)
            celdas{j} = sprintf('%d', v);
        else
            celdas{j} = sprintf('%.8g', v);
        end
    end
    fprintf(fid, '%s\n', strjoin(celdas, ','));
end
fclose(fid);
end
