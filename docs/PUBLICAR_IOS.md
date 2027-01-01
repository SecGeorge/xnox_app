# Publicar la app en la App Store sin Mac

La app se compila, se firma y se sube desde Codemagic con `codemagic.yaml`. No necesitas Mac.

**Nunca pongas en el repositorio** claves, contraseñas ni archivos `.p8`, `.p12` o `.mobileprovision`.

## Antes de enviar a revisión

TestFlight puedes usarlo sin esto, pero Apple casi seguro rechazará la app si falta algo de la lista:

- [ ] **Eliminar cuenta.** Lista en la app y en el servidor local; falta desplegarla en todos los gimnasios. Ver [Pendiente en el backend](#pendiente-en-el-backend).
- [ ] **Política de privacidad.** Agregar medidas corporales, nutrición, datos de salud, contacto de emergencia y registro del rostro. Hoy dice que el ingreso biométrico es solo por huella.
- [ ] **Página de eliminación de datos.** Dice "Perfil → Configuración de la cuenta". La ruta real será **Más → Eliminar mi cuenta**.
- [ ] **Gimnasio de prueba** con datos ficticios, una cuenta de socio y una de personal.
- [ ] **Tienda XNOX.** Si vende software o servicios digitales, ocultarlos en iOS: Apple exige compra integrada para lo digital.

## Nombres exactos

Deben coincidir letra por letra con `codemagic.yaml`.

| Qué | Valor | Dónde |
|---|---|---|
| Bundle ID | `com.xnoxsoft.app` | Apple Developer, App Store Connect y Firebase |
| Integración de App Store Connect | `codemagic-xnox` | Codemagic |
| Grupo de variables | `ios_config` | Codemagic |
| Variable | `APP_STORE_APPLE_ID` | Grupo `ios_config` |
| Variable | `FIREBASE_IOS_API_KEY` | Grupo `ios_config` |
| Variable | `FIREBASE_IOS_APP_ID` | Grupo `ios_config` |
| Flujo | `iOS TestFlight` | Codemagic, al iniciar la compilación |

## Paso 0. Probar Codemagic sin cuenta de Apple

Comprueba que la app compila para iPhone antes de pagar nada:

1. Entra a <https://codemagic.io/signup> con tu cuenta de GitHub y elige la **cuenta personal**.
2. Agrega la app desde GitHub, repositorio `xnox_app`, tipo Flutter, y elige usar `codemagic.yaml`.
3. **Start new build**: rama `ios-release`, flujo `iOS prueba sin firma`.
4. Si termina en verde, abre `captura.png` en los artefactos: es la app abierta en un iPhone simulado.

No firma ni sube nada, y no necesita claves. Gasta minutos del plan gratis. No sirve para instalar la app en un iPhone real ni para probar notificaciones o cámara: eso requiere los pasos siguientes.

## Paso 1. Apple Developer

En <https://developer.apple.com/account>:

1. Inscríbete en el Apple Developer Program. Conviene una cuenta de **empresa**: Apple pide que las apps con información sensible las publique una entidad legal, y esta maneja datos de salud y biometría.
2. En **Certificates, Identifiers & Profiles > Identifiers**, crea un **App ID** de tipo App:
   - Description: `XNET`
   - Bundle ID, opción Explicit: `com.xnoxsoft.app`
   - Capabilities: marca **Push Notifications**. Sin esto la firma falla.
3. En **Keys**, crea una clave con **Apple Push Notifications service (APNs)**. Descarga el `.p8` y anota el Key ID. Solo se descarga una vez.

## Paso 2. Firebase

En <https://console.firebase.google.com>, proyecto `xnoxsoft-6ade4`:

1. **Configuración del proyecto > Tus apps > Agregar app > iOS**, con el Bundle ID `com.xnoxsoft.app`.
2. Descarga `GoogleService-Info.plist`. **No lo copies al repositorio.** Ábrelo con un editor de texto y anota:
   - `API_KEY`, que será `FIREBASE_IOS_API_KEY`
   - `GOOGLE_APP_ID`, que será `FIREBASE_IOS_APP_ID`
3. En **Cloud Messaging**, en la app iOS, sube la clave APNs `.p8` con su Key ID y tu Team ID.

## Paso 3. App Store Connect

En <https://appstoreconnect.apple.com>:

1. **Apps > + > Nueva app**: iOS, idioma principal español, Bundle ID `com.xnoxsoft.app`, SKU `xnoxsoft-app` (o el que prefieras).
2. En **Información de la app**, copia el **Apple ID**: es un número y será `APP_STORE_APPLE_ID`.
3. **Usuarios y acceso > Integraciones > App Store Connect API**: genera una clave con acceso **App Manager**. Descarga el `.p8` (solo una vez) y anota el Key ID y el Issuer ID.

Esta clave `.p8` es distinta de la de APNs del paso 1.

## Paso 4. Codemagic

Usa tu **cuenta personal**, no un equipo: los equipos no tienen minutos gratis. El plan gratis da 250 minutos al mes en Mac mini M2.

1. Agrega la app desde GitHub, repositorio `xnox_app`.
2. En la configuración de la cuenta, **Integrations > Developer Portal**: agrega la clave de App Store Connect con el nombre `codemagic-xnox`, el Issuer ID, el Key ID y el `.p8` del paso 3.
3. En **codemagic.yaml settings > Code signing identities**:
   - **iOS certificates > Generate certificate**: tipo **Apple Distribution**, con la clave `codemagic-xnox`. Descarga el certificado y su contraseña y guárdalos fuera del repositorio. Después súbelo en **Upload certificate**.
   - Crea el perfil en Apple Developer, **Profiles > + > App Store Connect**, con el App ID `com.xnoxsoft.app` y ese certificado.
   - **iOS provisioning profiles > Fetch profiles**: descarga ese perfil. Debe mostrar una marca verde junto a Certificate.
4. En la app, **Environment variables**: crea las tres variables en el grupo `ios_config`, marcadas como **Secret**.
5. **Start new build**: rama `ios-release`, flujo `iOS TestFlight`. Codemagic solo ve la rama si ya la subiste a GitHub.

Las compilaciones son siempre manuales. El build number sube solo: toma el mayor entre TestFlight y `pubspec.yaml` y le suma 1.

La versión visible sale de `pubspec.yaml` (`1.0.11`). Súbela cuando una versión ya esté publicada en la App Store.

## Paso 5. TestFlight

1. Espera a que App Store Connect termine de procesar el build.
2. En **TestFlight > Pruebas internas**, crea un grupo y agrégate. Los probadores internos no necesitan revisión de Apple.
3. Instala **TestFlight** en un iPhone y prueba, como mínimo:
   - [ ] Código de gimnasio e inicio de sesión como socio y como personal
   - [ ] Escáner QR
   - [ ] Foto de perfil con la cámara y con la galería
   - [ ] Grabar un video de ejercicio
   - [ ] Descargar el QR a Fotos
   - [ ] Notificación con la app abierta, en segundo plano y cerrada
   - [ ] Fin del descanso con la pantalla bloqueada
   - [ ] Voz y sonidos del entrenamiento
   - [ ] Más > Política de privacidad
   - [ ] Que no aparezca "Lector de pagos" en Ajustes

Para probadores externos, cambia `submit_to_testflight` a `true`: pasa por una revisión beta de Apple.

## Paso 6. Enviar a revisión

Completa la ficha, la privacidad, la clasificación por edad y las notas para el revisor. Elige el build y pulsa **Enviar para revisión**. `submit_to_app_store` está en `false`, así que Codemagic nunca lo hace por ti.

---

## Borrador de la ficha

**Nombre** (máx. 30): `XNET: tu gimnasio`

**Subtítulo** (máx. 30): `Membresía, rutinas y reservas`

**Categoría:** Salud y forma física

**Palabras clave** (máx. 100 bytes, de 3 letras o más):
`gym,entrenamiento,ejercicio,nutrición,clases,socio,fitness,medidas,pesas,asistencia`

**Descripción:**

> XNET es la app de los gimnasios que trabajan con XNOX SOFT. Escribe el código de tu gimnasio, entra con tu cuenta y lleva tu entrenamiento en el teléfono.
>
> SI ERES SOCIO
> • Consulta tu plan, tu vencimiento y tus asistencias
> • Entra al gimnasio con tu código QR
> • Sigue tus rutinas y registra series, pesos y descansos
> • Anota tus medidas y mira tu avance
> • Lleva tu nutrición y tus metas diarias
> • Reserva clases y citas
> • Recibe los avisos de tu gimnasio
>
> SI TRABAJAS EN EL GIMNASIO
> • Registra socios, renovaciones y ventas
> • Marca asistencias con el escáner QR
> • Arma rutinas y planes de nutrición
> • Revisa el resumen del día
>
> Necesitas el código de un gimnasio que use XNOX SOFT. Algunas funciones dependen de lo que tu gimnasio tenga activado.
>
> La información de entrenamiento y nutrición es orientativa y no reemplaza el consejo de un profesional de la salud.

**URL de privacidad:** `https://www.xnoxsoft.es/legal/privacidad/`

**URL de soporte:** `https://www.xnoxsoft.es/#contacto`

### Notas para el revisor

Completa lo que está entre corchetes. No guardes las contraseñas en este archivo.

> XNET is a companion app for gyms that use the XNOX SOFT management system. The interface is in Spanish.
>
> HOW TO SIGN IN
> 1. On first launch, enter the gym code: [GYM CODE]
> 2. Member account: choose the client user type. Username [USER], password [PASSWORD]
> 3. Staff account: choose the staff user type. Username [USER], password [PASSWORD]
> All data in this gym is fictitious.
>
> PAYMENTS
> Payments in the app are only for gym memberships and physical products used at the gym (Guideline 3.1.3(e)). Yape is a Peruvian mobile wallet; the transfer happens outside the app and the gym confirms it. No digital content is sold.
>
> FINGERPRINT / FACE
> The app does not capture biometric data and does not use the iPhone camera or Face ID for this. If the gym enables it, the app asks the gym's own entrance device to start enrolment, after the member's consent.
>
> ACCOUNT DELETION
> Más > Eliminar mi cuenta (member account).

Quita la frase "No digital content is sold" si la Tienda XNOX vende algo digital, y no envíes la sección de eliminación hasta que la opción esté activa.

---

## Cuestionario de privacidad

Según el código, la app envía estos datos al servidor del gimnasio. En todos: **vinculados al usuario: sí**, **rastreo: no**, **finalidad: funcionalidad de la app**. Coinciden con `ios/Runner/PrivacyInfo.xcprivacy`.

| Tipo en App Store Connect | Qué es en la app |
|---|---|
| Nombre | Nombre y apellidos |
| Número de teléfono | Teléfono del socio |
| Dirección física | Dirección y urbanización |
| Otra información de contacto | Nombre y teléfono del contacto de emergencia |
| Salud | Enfermedades declaradas, seguro y medidas corporales |
| Forma física | Rutinas, series, pesos y sesiones |
| Información sensible | Pedido de registro de huella o rostro en el equipo del gimnasio |
| Fotos o videos | Foto de perfil, imágenes y videos que sube el personal |
| Otro contenido del usuario | Recomendaciones y registro de comidas |
| Historial de compras | Pedidos, ventas y pagos de membresía |
| ID de usuario | DNI o código de socio e ID interno |
| ID de dispositivo | Token de notificaciones de Firebase |
| Otros tipos de datos | Fecha de nacimiento, género y asistencias |

- La app no tiene publicidad de terceros, analítica ni ubicación.
- Tu política también menciona correo electrónico y registros de errores. No encontré que la app los envíe: si el servidor los guarda, decláralos.

**Cifrado:** `Info.plist` declara que no usa cifrado sujeto a permisos, porque el código solo usa HTTPS.

## Capturas

Solo iPhone, así que no hacen falta de iPad. Entre 1 y 10 por tamaño, en PNG o JPG y sin transparencia.

| Pantalla | Tamaño vertical en píxeles | ¿Hace falta? |
|---|---|---|
| iPhone con Dynamic Island, grande | 1320 × 2868, 1290 × 2796 o 1260 × 2736 | Recomendada: Apple la reduce para los demás |
| iPhone con Dynamic Island, mediana | 1206 × 2622 o 1179 × 2556 | Apple pide al menos una; revisa si App Store Connect acepta la grande reducida |

Deben ser de la app en iPhone: no uses capturas de Android. Sin un iPhone de ese tamaño, puedes pedir prestado uno con TestFlight.

Sugeridas: inicio del socio, rutina en curso, código QR, medidas, nutrición y reservas. Usa datos ficticios.

---

## Pendiente en el backend

La app ya llama a `usuarios.php` así:

```json
{
  "metodo": "eliminar_cuenta",
  "idUsuario": "123",
  "password": "la que escribe el socio",
  "token_sesion": "token firmado del login"
}
```

Respuesta si se eliminó: `{"voit_exito": 1}`. Si no: `{"voit_exito": 0, "voit_mensaje": "Contraseña incorrecta"}`.

El método ya existe en el servidor local (`sp_usuario_cliente_eliminar_cuenta`) y falta desplegarlo. Por decisión del negocio:

- **Borra** el usuario, la contraseña, las sesiones y los avisos al teléfono.
- **Conserva** la ficha del cliente y su historial: contratos, pagos, asistencias, medidas y entrenamiento.
- Exige el token del socio y su contraseña.

**Riesgo en la revisión:** Apple pide borrar también los datos personales asociados, salvo los que la ley obligue a conservar. La pantalla dice qué se conserva y que su borrado se pide en recepción, pero Apple puede pedir más.

La opción ya está activa (`eliminarCuentaDisponible = true`). Despliega el método y el SQL en **todos** los gimnasios antes de publicar: donde falte, la app dirá que no se pudo eliminar.

## Fuentes oficiales

- [Requisitos vigentes de Apple](https://developer.apple.com/news/upcoming-requirements/)
- [Normas de revisión](https://developer.apple.com/app-store/review/guidelines/)
- [Eliminación de cuentas](https://developer.apple.com/support/offering-account-deletion-in-your-app/)
- [Tamaños de capturas](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/)
- [Firma de iOS en Codemagic](https://docs.codemagic.io/yaml-code-signing/signing-ios/)
- [Publicar en App Store Connect con Codemagic](https://docs.codemagic.io/yaml-publishing/app-store-connect/)
- [Precios de Codemagic](https://docs.codemagic.io/billing/pricing/)
