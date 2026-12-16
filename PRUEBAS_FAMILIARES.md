# MELOMUS Hogar y Kids · 16 de diciembre de 2026

La rama local codex/familia parte de e7af819. Una aplicación contiene ambos modos. Se eligió el identificador provisional app.melomus.hogar en ambas plataformas. El APK está firmado para depuración. El AAB carece de firma de distribución.

## Alcance de las pruebas

Se ejecutó npm run test:familia en Windows con Node 24 y Chrome. La prueba web intercepta las llamadas de registro y solicitud infantil. Dos contextos de Chrome usan los servicios de inicio de sesión y sincronización con respuestas simuladas y una tabla de tareas en memoria. Se comprobó que las altas independientes sobreviven y que se elimina solo la seleccionada al reconciliar. No se probó el canal Realtime de Supabase, la edición simultánea del mismo registro ni la totalidad de módulos en varios equipos. La recarga sin conexión se probó en la bienvenida, sin una sesión autenticada.

Las pruebas de PostgreSQL usan PGlite con tablas mínimas, perfiles ficticios y funciones auxiliares simuladas. Comprueban la separación de recordatorios, metas y presupuestos, el bloqueo por intentos, el acceso al panel con PIN y la exclusión de una tarea privada. No validan las políticas desplegadas ni todos los procedimientos existentes.

## Antes de usar datos familiares

El APK incorpora la configuración pública de Supabase del repositorio. Las acciones pueden escribir en esa base. Los enlaces nativos apuntan a https://melomus.vercel.app. La web pública permanece sin cambios. No se identificó facturación comercial en el cliente. Las suscripciones push, las cuentas del hogar y la caducidad de enlaces y sesiones de seguridad se conservan.

1. Las cuatro migraciones de diciembre se aplicaron mediante Supabase. Verificar el historial antes de cualquier despliegue posterior.
2. Validar el registro con correo real, invitación del segundo adulto, aprobación y revocación infantil, sincronización entre dos teléfonos, acceso desde otra familia y recuperación tras desconexión. Las colas antiguas sin identificador de cuenta se conservan sin reenviarse automáticamente. Revisarlas antes de actualizar dispositivos con cambios pendientes.
3. En Android, instalar el APK de prueba en un teléfono de ensayo. En la bienvenida se puede pegar una invitación en Vincular MELOMUS Kids. El PIN se vuelve a solicitar al ocultar la app. La sesión de servidor propuesta dura 30 minutos.
4. Probar la PWA en HTTPS con la versión nueva. En Chrome se ofrece Instalar MELOMUS cuando el navegador habilita la instalación. En Safari usar Compartir y Agregar a inicio.

## Distribución

Para reconstruir, usar npm ci, npm run test:familia y npm run mobile:sync. En Windows con JDK 21 y SDK de Android, ejecutar gradlew.bat assembleDebug y gradlew.bat :app:bundleRelease en android. El comando node icons.mjs regenera tamaños a partir del logo existente.

Para Google Play falta confirmar el identificador, firmar con la clave de distribución y validar en pruebas internas. Para iOS abrir ios/App/App.xcodeproj en Xcode sobre macOS, elegir equipo, configurar firma, compilar y probar en TestFlight. Antes de enviar, validar tratamiento de datos infantiles, eliminación de cuentas, privacidad, material de tienda y contactos de soporte. No se crearon fichas ni se enviaron versiones.

## Verificación posterior en Supabase

El proyecto de MELOMUS Hogar se reactivó en su plan gratuito. El historial remoto incluye las cuatro migraciones de diciembre guardadas en esta rama. La última habilita operaciones de la aplicación para el rol autenticado bajo las políticas por fila y restringe la salud de cada adulto.

En producción se ejecutó una prueba SQL con dos cuentas sintéticas en una transacción revertida. Se probaron creación de familia, invitación y unión del segundo adulto, lectura y edición de recordatorios, aislamiento de presupuestos, salud y tareas, invitación infantil, aprobación, PIN, panel, calendario, hábito, tarea, puntos y revocación. Se conservaron los recuentos originales de cuentas, perfiles, miembros y familias. No se enviaron correos. La confirmación por email está habilitada y queda una cuenta sin confirmar.

La web de Vercel aún sirve una versión anterior. Evitar mezclar clientes antiguos y nuevos con datos reales hasta publicar y comprobar la actualización. Quedan pendientes la entrega de correo y el inicio de sesión desde dispositivos físicos, eventos en vivo de Realtime, la instalación móvil y la revisión de avisos de Supabase sobre funciones privilegiadas y contraseñas filtradas. No se comprobó ningún proveedor externo de cobros.
