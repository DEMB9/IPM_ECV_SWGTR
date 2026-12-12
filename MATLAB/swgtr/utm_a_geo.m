function [lat, lon] = utm_a_geo(E, N, zona, sur)
% UTM_A_GEO  Coordenadas UTM (WGS 84) a latitud y longitud en grados decimales.
% Fórmulas inversas de la proyección transversa de Mercator (Snyder 1987, ec. 8-12 a 8-25).
% Error menor a 1 m dentro de la zona; no requiere Mapping Toolbox.
%   E, N : este y norte en metros (escalares o arreglos del mismo tamaño)
%   zona : zona UTM (1..60);  sur : true si es hemisferio sur
a  = 6378137;  f = 1 / 298.257223563;  k0 = 0.9996;
e2 = f * (2 - f);  ep2 = e2 / (1 - e2);
x = E - 500000;
y = N;
if sur, y = y - 1e7; end
mu = y / k0 / (a * (1 - e2/4 - 3*e2^2/64 - 5*e2^3/256));
e1 = (1 - sqrt(1 - e2)) / (1 + sqrt(1 - e2));
phi1 = mu + (3*e1/2 - 27*e1^3/32) * sin(2*mu) + (21*e1^2/16 - 55*e1^4/32) * sin(4*mu) ...
          + (151*e1^3/96) * sin(6*mu) + (1097*e1^4/512) * sin(8*mu);
s1 = sin(phi1);  c1 = cos(phi1);  t1 = tan(phi1);
C1 = ep2 * c1.^2;  T1 = t1.^2;
N1 = a ./ sqrt(1 - e2 * s1.^2);
R1 = a * (1 - e2) ./ (1 - e2 * s1.^2).^1.5;
D  = x ./ (N1 * k0);
lat = phi1 - (N1 .* t1 ./ R1) .* (D.^2/2 ...
      - (5 + 3*T1 + 10*C1 - 4*C1.^2 - 9*ep2) .* D.^4/24 ...
      + (61 + 90*T1 + 298*C1 + 45*T1.^2 - 252*ep2 - 3*C1.^2) .* D.^6/720);
lon = (D - (1 + 2*T1 + C1) .* D.^3/6 ...
      + (5 - 2*C1 + 28*T1 - 3*C1.^2 + 8*ep2 + 24*T1.^2) .* D.^5/120) ./ c1;
lat = lat * 180/pi;
lon = (6*zona - 183) + lon * 180/pi;
end
