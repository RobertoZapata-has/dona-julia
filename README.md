# Doña Julia · pedidos

Menú online de Doña Julia, casa de comidas caseras. El cliente arma el pedido en el carrito y lo envía armado por WhatsApp, con el total, la forma de pago y el alias para transferir.

- Todo lo editable (WhatsApp, alias, titular, pedido mínimo, horarios, zonas de envío y el menú) está en el objeto `CFG` y la lista `MENU` al principio del `<script>` de `index.html`.
- Para publicarlo: Settings → Pages → Deploy from a branch → `main` / root.

## Demo del sistema completo (`demo.html`)

Una sola página con un selector arriba para pasar entre las tres partes:

- **Doña Julia** (`#admin`): ventas del día, carta con precios editables y platos agotados, mesas con su QR y cobro, opiniones.
- **Cocina** (`#cocina`): comandas de salón y delivery, Nuevos → En cocina → Para servir, avisos de "llamar a la moza" y "pide la cuenta".
- **Cliente delivery** (`#delivery`): pide desde su casa con delivery o retiro, paga (Mercado Pago simulado, transferencia o efectivo) y sigue el pedido hasta que llega.
- **Cliente en la mesa** (`#mesa-1` a `#mesa-6`): carta, seguimiento del pedido, llamar a la moza, pagar (Mercado Pago simulado, efectivo o transferencia) y calificar.

Los datos de la demo se guardan en el navegador del dispositivo y se sincronizan entre pestañas. La versión real va a usar una base de datos (Supabase) para conectar varios celulares.
