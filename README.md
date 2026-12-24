# Ritual para iPhone

Ritual reúne tu agenda de hábitos, tus rutinas paso a paso y un diario privado. Puedes pedirle al coach que prepare recordatorios, ajustar las horas en el chat y consultar lo que registraste durante el día.

**[Descargar código fuente en ZIP](https://github.com/xelesta/Ritual/archive/refs/heads/main.zip)** · [Guía de uso y pruebas](apps/ios/README.md)

La descarga contiene el proyecto de Xcode de la compilación 26. Para probarlo necesitas una Mac con Xcode y un simulador o iPhone con iOS 26 o posterior.

<p align="center">
  <img src="docs/screens/ios-chat.png" width="30%" alt="Chat del coach con accesos rápidos para agua y estiramientos">
  <img src="docs/screens/ios-chat-horario.png" width="30%" alt="Revisión del horario antes de activar los recordatorios">
  <img src="docs/screens/ios-chat-registro.png" width="30%" alt="Consulta de registros y hora del próximo aviso">
</p>

*Capturas del simulador con datos de prueba.*

## Probar Ritual

1. Descomprime el ZIP o clona este repositorio.
2. Abre `apps/ios/Ritual.xcodeproj` en Xcode. El proyecto ya está generado.
3. Selecciona el esquema **Ritual**, elige un simulador de iPhone y pulsa **⌘R**.
4. Crea tu primera rutina o importa el [plan de ejemplo](contracts/example.json). En **Hoy → Hablar con mi coach**, prueba «Recuérdame estirarme cada hora de 9 a 17». Revisa el horario antes de guardarlo.

Para ejecutar en tu propio iPhone, selecciona tu equipo de desarrollo en **Signing & Capabilities** de la app y del widget. Usa identificadores de paquete únicos y conserva el prefijo de la app en el widget. Si personalizas el grupo de llavero compartido, actualiza también el valor de `GlanceGroup` de ambos destinos. El ZIP contiene código fuente y requiere compilación y firma para instalarse en el teléfono.

## Qué puedes hacer

- **Hoy** reúne rutinas, hábitos, lectura y metas. El widget y las actividades en vivo permiten seguir el día y los temporizadores.
- **Coach** prepara avisos diarios, consulta registros y recupera mensajes del chat. La conversación libre usa Apple Intelligence cuando está disponible. Los comandos compatibles de agenda y hábitos funcionan sin el modelo.
- **Diario** conserva registros, reflexiones y fotos de evolución. Puedes asociar el mismo producto a varios pasos.
- **Por comprar** guarda pendientes desde una rutina y permite buscar coincidencias en una tienda mexicana.

## Privacidad y servicios opcionales

La app guarda el perfil localmente y funciona sin configurar un servidor. El historial de chat se queda en el dispositivo. Al pedir una búsqueda en tienda, se envían términos del campo que puedes editar. También puedes guardar el pendiente sin consultar la tienda. El [servicio para redes sociales](apps/social/README.md) requiere configuración y credenciales propias.

Evita subir planes personales, fotos, copias, exportaciones JSON o credenciales al repositorio o a incidencias públicas. Las exportaciones JSON pueden contener información sensible en texto claro.

## Pruebas

Desde la raíz del proyecto, ejecuta las pruebas locales en macOS con Xcode. Las pruebas opcionales de redes requieren Node.js 24.

```sh
./scripts/verify-ios.sh
node --test apps/social/social.test.mjs
```

La [guía de iOS](apps/ios/README.md) detalla las pruebas de interfaz, alarmas y transferencia entre simuladores. Usa perfiles ficticios para probar.
