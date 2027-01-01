// Recorre la app como un socio ficticio para tomar las capturas de la tienda.
//
// Entra a XNONX (gimnasio de pruebas), crea la cuenta del socio de prueba con
// una contraseña al azar y, al terminar, la elimina: así puede repetirse y no
// queda ninguna contraseña en el código.
//
// En cada pantalla imprime `CAPTURA:<nombre>` y espera: quien lo ejecuta
// (codemagic.yaml, flujo ios-capturas) toma la captura del simulador.
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:xnox_app/features/cliente/datos/repositorio_eliminar_cuenta.dart';
import 'package:xnox_app/features/login/dominio/entidades/sucursal.dart';
import 'package:xnox_app/main.dart' as app;

const _gimnasio = 'XNONX';
const _sede = 'Sede Demo';
const _dni = '10000013';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('capturas de la tienda', (tester) async {
    // Hay carruseles que giran solos: pumpAndSettle nunca terminaría.
    Future<void> esperar(int segundos) async {
      for (var i = 0; i < segundos * 5; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    Future<Finder> hallar(Finder f, {int segundos = 40}) async {
      for (var i = 0; i < segundos * 5; i++) {
        if (f.hitTestable().evaluate().isNotEmpty) return f.hitTestable().first;
        await tester.pump(const Duration(milliseconds: 200));
      }
      final textos = find
          .byType(Text)
          .hitTestable()
          .evaluate()
          .map((e) => (e.widget as Text).data)
          .nonNulls
          .join(' | ');
      throw TestFailure('No apareció: $f\nEn pantalla: $textos');
    }

    Future<void> tocar(Finder f) async {
      await tester.tap(await hallar(f));
      await esperar(1);
    }

    Future<void> escribir(String campo, String valor) async {
      await tester.enterText(
        await hallar(find.widgetWithText(TextField, campo)),
        valor,
      );
      await esperar(1);
    }

    Future<void> capturar(String nombre) async {
      FocusManager.instance.primaryFocus?.unfocus();
      await esperar(6); // que terminen de llegar las fotos
      // ignore: avoid_print
      print('CAPTURA:$nombre');
      await esperar(6);
    }

    final azar = Random.secure();
    final clave = List.generate(
      20,
      (_) => 'abcdefghjkmnpqrstuvwxyz23456789'[azar.nextInt(31)],
    ).join();

    app.main();
    await escribir('Código de gimnasio', _gimnasio);
    // Consulta dos servidores: si la red falla un momento, se reintenta.
    for (var i = 0; i < 3; i++) {
      await tocar(find.text('Continuar'));
      for (var s = 0; s < 25 && find.text('Cliente').evaluate().isEmpty; s++) {
        await esperar(1);
      }
      if (find.text('Cliente').evaluate().isNotEmpty) break;
    }

    // El enlace para registrarse solo sale con el tipo Cliente.
    await tocar(find.text('Cliente'));
    await tocar(find.text('Regístrate'));
    await hallar(find.byType(DropdownButtonFormField<Sucursal>));
    await esperar(4); // que carguen las sedes
    await tocar(find.byType(DropdownButtonFormField<Sucursal>));
    await tocar(find.text(_sede));
    await escribir('DNI', _dni);
    await escribir('Contraseña', clave);
    await escribir('Confirmar contraseña', clave);
    FocusManager.instance.primaryFocus?.unfocus();
    await esperar(1);
    await tocar(find.text('CREAR CUENTA'));

    await escribir('Usuario', _dni);
    await escribir('Contraseña', clave);
    FocusManager.instance.primaryFocus?.unfocus();
    await esperar(1);
    await tocar(find.text('INGRESAR'));
    await hallar(find.text('Más'));

    try {
      // La app invita a poner foto de perfil la primera vez que se entra.
      await tocar(find.text('Ahora no'));
      await capturar('01_inicio');
      await tocar(find.text('Rutinas'));
      await capturar('02_rutinas');
      await tocar(find.text('Más'));
      await tocar(find.text('Mi avance'));
      await capturar('03_avance');
    } finally {
      final error = await RepositorioEliminarCuenta().eliminar(clave);
      // ignore: avoid_print
      print('CUENTA_DE_PRUEBA: ${error ?? 'eliminada'}');
    }
  }, timeout: const Timeout(Duration(minutes: 12)));
}
