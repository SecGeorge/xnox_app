import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xnox_app/core/widgets/barra_estado.dart';

void main() {
  Future<SystemUiOverlayStyle?> estilo(WidgetTester t, Widget pantalla) async {
    await t.pumpWidget(
      MaterialApp(
        builder: (_, child) => BarraEstado.sobreClaro(child: child!),
        home: pantalla,
      ),
    );
    await t.pumpAndSettle();
    return SystemChrome.latestStyle;
  }

  const ios = TargetPlatformVariant({TargetPlatform.iOS});

  testWidgets('en iPhone, sobre fondo claro la hora va oscura', (t) async {
    final e = await estilo(t, const Scaffold(body: Text('x')));
    expect(e?.statusBarBrightness, Brightness.light);
  }, variant: ios);

  testWidgets('sobre una foto va blanca y vuelve al desplazarla', (t) async {
    final e = await estilo(
      t,
      Scaffold(
        body: ListView(
          padding: EdgeInsets.zero,
          children: const [
            BarraEstado.sobreFoto(child: SizedBox(height: 300)),
            SizedBox(height: 2000),
          ],
        ),
      ),
    );
    expect(e?.statusBarBrightness, Brightness.dark);
    await t.drag(find.byType(ListView), const Offset(0, -500));
    await t.pumpAndSettle();
    expect(SystemChrome.latestStyle?.statusBarBrightness, Brightness.light);
  }, variant: ios);

  testWidgets('un AppBar oscuro mantiene la hora blanca', (t) async {
    final e = await estilo(
      t,
      Scaffold(appBar: AppBar(backgroundColor: const Color(0xFF14213D))),
    );
    expect(e?.statusBarBrightness, Brightness.dark);
  }, variant: ios);

  testWidgets('en Android no se añade nada', (t) async {
    await estilo(t, const Scaffold(body: Text('x')));
    expect(find.byType(AnnotatedRegion<SystemUiOverlayStyle>), findsNothing);
  }, variant: const TargetPlatformVariant({TargetPlatform.android}));
}
