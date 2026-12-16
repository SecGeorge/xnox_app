import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:xnox_app/features/publicidad/datos/repositorio_redes.dart';

img.Image _leer(FotoRed f) => img.decodeJpg(f.jpeg)!;

void main() {
  test('una foto muy alta recibe bordes hasta 4:5 y sale en JPEG', () {
    final png = img.encodePng(img.Image(width: 500, height: 1500));
    final f = prepararImagen(png)!;
    final r = _leer(f);
    expect(f.jpeg.sublist(0, 2), [0xFF, 0xD8]);
    expect(f.ajustada, isTrue);
    expect(r.height, 1440);
    expect(r.width, 1152); // 1440 * 0.8
  });

  test('una foto muy ancha recibe bordes hasta 1.91:1', () {
    final f = prepararImagen(img.encodePng(img.Image(width: 3000, height: 1000)))!;
    final r = _leer(f);
    expect(f.ajustada, isTrue);
    expect(r.width, 1440);
    expect(r.height, (1440 / 1.91).round());
  });

  test('una foto dentro del rango no se toca salvo el tamaño', () {
    final f = prepararImagen(img.encodePng(img.Image(width: 1000, height: 800)))!;
    final r = _leer(f);
    expect(f.ajustada, isFalse);
    expect((r.width, r.height), (1000, 800));
  });

  test('bytes que no son imagen devuelven null', () {
    expect(prepararImagen(img.encodePng(img.Image(width: 1, height: 1)).sublist(0, 10)), isNull);
  });
}
