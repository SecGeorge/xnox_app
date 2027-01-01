import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xnox_app/core/tema/controlador_marca.dart';
import 'package:xnox_app/core/widgets/logo_gimnasio.dart';

void main() {
  testWidgets('sin logo del gimnasio se ve el del icono de la app', (t) async {
    final original = ControladorMarca.instancia.marca.value;
    addTearDown(() => ControladorMarca.instancia.marca.value = original);
    for (final nombre in [null, 'Gimnasio Prueba']) {
      ControladorMarca.instancia.marca.value =
          MarcaGimnasio(paleta: original.paleta, nombre: nombre);
      await t.pumpWidget(
        const MaterialApp(home: Center(child: LogoGimnasio(tamano: 88))),
      );
      final imagen = t.widget<Image>(find.byType(Image)).image as AssetImage;
      expect(imagen.assetName, 'assets/imagenes/marca/isotipo_xnox.png');
      expect(t.getSize(find.byType(LogoGimnasio)), const Size(88, 88));
    }
  });
}
