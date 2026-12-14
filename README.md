# Doña Julia · sistema de pedidos

Casa de comidas caseras. Pedidos de delivery, retiro y mesas, con cocina en vivo y panel para Julia.

## Páginas

| Archivo | Para qué |
|---|---|
| `index.html` | **La app real**, conectada a Supabase. Según el link muestra cada parte: |
| | `./` → carta para pedir delivery o retiro |
| | `./#mesa-1` … `./#mesa-6` → cliente sentado en la mesa (QR) |
| | `./#cocina` → pantalla de la cocina (pide usuario) |
| | `./#admin` → panel de Julia: ventas, delivery, mesas y QR, carta y precios, opiniones, ajustes (pide usuario) |
| `demo.html` | Demo sin base de datos, con datos de ejemplo y un selector para pasar entre las partes. |
| `whatsapp.html` | Plan B: arma el pedido y lo manda por WhatsApp, sin base de datos. |

## Puesta en marcha

1. Seguir **[SUPABASE.md](SUPABASE.md)**: crear el proyecto, correr `supabase/schema.sql` y completar `config.js`.
2. Activar GitHub Pages: Settings → Pages → Deploy from a branch → `main` / root.

## Archivos

- `supabase/schema.sql` — tablas, seguridad, funciones y la carta inicial. Se puede volver a correr.
- `config.js` — URL y clave pública de Supabase.
- `manifest*.webmanifest`, `icon-*.png` — para instalarla como app en el celular.
- `julia.webp` — ilustración de Doña Julia.
