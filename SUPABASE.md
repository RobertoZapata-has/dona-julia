# Conectar Doña Julia a Supabase

Supabase es la base de datos donde quedan guardados la carta, los pedidos, las mesas y las opiniones. Gracias a eso, un pedido hecho desde el celular de un cliente aparece al instante en la compu de la cocina y en el celular de Julia.

Se hace una sola vez y lleva unos 20 minutos. Conviene hacerlo desde una computadora.

---

## 1. Crear la cuenta (a nombre de Julia)

1. Entrá a **supabase.com** y tocá **Start your project**.
2. Elegí **Continue with GitHub** y entrá con el GitHub de Julia. Así la cuenta y los datos del negocio quedan a su nombre.

## 2. Crear el proyecto

1. Tocá **New project**.
2. Completá:
   - **Name:** `dona-julia`
   - **Database Password:** tocá **Generate a password** y guardala en un lugar seguro (no se usa en el día a día, pero no se puede recuperar).
   - **Region:** **South America (São Paulo)**, la más cercana a Mendoza.
   - **Plan:** Free.
3. Tocá **Create new project** y esperá un par de minutos a que termine de prepararse.

## 3. Crear el usuario de Julia (para entrar al panel y a la cocina)

1. Menú de la izquierda: **Authentication → Users**.
2. **Add user → Create new user**.
3. Poné el **mail de Julia** y una **contraseña** que ella recuerde. Marcá **Auto Confirm User**.
4. Tocá **Create user**.

> Con ese mail y esa contraseña se entra al panel (`#admin`) y a la cocina (`#cocina`). Si querés un usuario aparte para la compu de la cocina, o uno para vos, creá otro igual.

## 4. Cerrar los registros nuevos

Para que nadie más pueda crearse una cuenta:

1. **Authentication → Sign In / Providers**.
2. Desactivá **Allow new users to sign up** y guardá.

## 5. Crear las tablas y cargar la carta

1. En GitHub, abrí el archivo **`supabase/schema.sql`** de este repo y tocá el botón **Copy raw file** (el ícono de copiar arriba a la derecha).
2. En Supabase: menú de la izquierda **SQL Editor → New query** y pegá todo.
3. **Importante:** buscá la línea que dice `MAIL_DE_JULIA@ejemplo.com` (está casi al principio) y cambiala por el **mismo mail del paso 3**. Si creaste más usuarios, agregá una línea igual por cada mail:
   ```sql
   insert into staff (email) values ('otro@mail.com') on conflict do nothing;
   ```
4. Tocá **Run** (o Ctrl + Enter). Tiene que decir **Success. No rows returned**.

Esto crea las tablas, la seguridad (los clientes no pueden ver pedidos ajenos ni cambiar precios), la carta de Julia con sus precios y las 6 mesas. Se puede volver a correr sin borrar nada.

## 6. Copiar la dirección y la clave del proyecto

1. Abajo a la izquierda: **Project Settings**.
2. En **Data API** copiá la **Project URL** (algo como `https://abcdxyz.supabase.co`).
3. En **API Keys** copiá la **Publishable key** (empieza con `sb_publishable_`). Si no aparece, en la pestaña **Legacy API Keys** sirve la clave **anon public** (empieza con `eyJ`).

> Esta clave **se puede publicar**: es la que usa la página para leer la carta y mandar pedidos. La seguridad está en la base de datos.
> La que **nunca** hay que pegar en ningún lado es la **secret** / **service_role**.

## 7. Pegarlas en la página

1. En GitHub abrí **`config.js`** y tocá el lápiz (**Edit this file**).
2. Completá las dos líneas:
   ```js
   window.DJ_CONFIG = {
     SUPABASE_URL: 'https://abcdxyz.supabase.co',
     SUPABASE_ANON_KEY: 'sb_publishable_...'
   };
   ```
3. Tocá **Commit changes**. En uno o dos minutos GitHub Pages publica el cambio.

## 8. Probar que todo anda

1. Entrá a `https://USUARIO.github.io/dona-julia/#admin` y logueate con el mail y la contraseña del paso 3.
2. Desde otro celular abrí `https://USUARIO.github.io/dona-julia/` y hacé un pedido de prueba.
3. Tiene que aparecer en **Cocina** (y sonar, si tocaste "Activar sonido y pantalla").
4. Probá una mesa: `https://USUARIO.github.io/dona-julia/#mesa-1`.
5. Para borrar los pedidos de prueba: en Supabase, **Table Editor → pedidos**, seleccioná las filas y borralas.

## 9. Dejar a Rober como ayudante

**Organization settings → Team → Invite member**, con el mail de Rober y rol **Developer**. Así puede ayudar con cambios sin tener la cuenta de Julia.

---

## Cada aparato con su función

| Aparato | Qué abre | Cómo dejarlo |
|---|---|---|
| Compu de la rotisería | `…/dona-julia/#cocina` | Chrome a pantalla completa (F11), tocar **Activar sonido y pantalla**, y en Windows poner que la pantalla no se apague nunca. |
| Celular de Julia | `…/dona-julia/#admin` | En Chrome: menú ⋮ → **Agregar a pantalla de inicio**. Queda como app. |
| Clientes en las mesas | QR de cada mesa | Se imprimen desde **Panel → Mesas**, una vez que el repo quede en su lugar definitivo (el link no cambia más). |
| Clientes de delivery | `…/dona-julia/` | En el WhatsApp del local, Instagram y estados. |

## Bueno saber

- **El plan gratis pausa el proyecto si pasa una semana casi sin uso.** Con pedidos todos los días no pasa. Si cierra por vacaciones, antes llega un mail de aviso; alcanza con entrar al panel de Supabase.
- **Cambios del día a día** (precios, agotados, alias, zonas, horarios) se hacen desde **Panel**, no hace falta tocar Supabase.
- **Plan B:** si algún día Supabase no anda, `whatsapp.html` es la versión que arma el pedido y lo manda por WhatsApp, sin base de datos.
- **Mercado Pago automático** queda para una segunda etapa. Por ahora, si el cliente elige Mercado Pago, Julia le manda el link y confirma el pago desde **Panel → Delivery**.
