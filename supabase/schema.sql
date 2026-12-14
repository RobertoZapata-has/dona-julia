-- ============================================================
--  Doña Julia · base de datos para Supabase
--  Pegá TODO este archivo en Supabase → SQL Editor → New query → Run.
--  Se puede volver a correr sin romper nada (no borra pedidos ni la carta).
--
--  ANTES DE CORRER: cambiá el mail de abajo por el mail con el que
--  Julia va a entrar al panel (el mismo que cargues en Authentication → Users).
--  Si querés sumar otro (el tuyo, o el de la cocina), agregá otra línea igual.
-- ============================================================

create table if not exists staff (email text primary key);
insert into staff (email) values ('MAIL_DE_JULIA@ejemplo.com') on conflict do nothing;


-- ---------- Tablas ----------

-- Ajustes generales: alias, titular, WhatsApp, zonas de envío, pedido mínimo, horarios
create table if not exists config (
  k text primary key,
  v jsonb not null
);

-- La carta
create table if not exists menu (
  id         text primary key,
  cat        text not null,
  nombre     text not null,
  descr      text not null default '',
  precio     int  not null check (precio >= 0),
  disponible boolean not null default true,
  opciones   jsonb not null default '[]'::jsonb,   -- [{"t":"Guarnición","ch":[["Arroz",0],["Fideos",0]]}]
  orden      int  not null default 0
);

-- Pedidos de mesa, delivery y retiro
create table if not exists pedidos (
  id            uuid primary key default gen_random_uuid(),
  num           bigint generated always as identity (start with 101),
  creado        timestamptz not null default now(),
  tipo          text not null check (tipo in ('mesa','del','ret')),
  mesa          int,
  cliente       jsonb not null default '{}'::jsonb,   -- {"nom","dir","zona"}
  items         jsonb not null,                        -- [{"id","n","ops","unit","q","note"}]
  envio         int not null default 0,
  total         int not null,
  estado        text not null default 'nuevo'
                check (estado in ('nuevo','cocina','listo','camino','entregado','cancelado')),
  pago_metodo   text,                                  -- mp | tr | ef
  pago_ok       boolean not null default false,        -- el pago ya se confirmó
  pagado        boolean not null default false,        -- pedido cerrado y cobrado
  fuera_horario boolean not null default false,
  nota          text not null default ''
);
create index if not exists pedidos_creado_idx on pedidos (creado desc);

-- Avisos de las mesas: llamar a la moza, pedir la cuenta
create table if not exists avisos (
  id      bigint generated always as identity primary key,
  creado  timestamptz not null default now(),
  mesa    int not null,
  tipo    text not null check (tipo in ('moza','cuenta')),
  detalle text not null default '',
  hecho   boolean not null default false
);

-- Estado de cada mesa
create table if not exists mesas (
  n         int primary key,
  cuenta    text,                          -- forma de pago pedida, o null
  calificar boolean not null default false -- true = al cliente le aparece la calificación
);
insert into mesas (n) select generate_series(1, 6) on conflict do nothing;

-- Opiniones de los clientes
create table if not exists opiniones (
  id         bigint generated always as identity primary key,
  creado     timestamptz not null default now(),
  mesa       int,
  estrellas  int not null check (estrellas between 1 and 5),
  etiquetas  text[] not null default '{}',
  comentario text not null default ''
);


-- ---------- Quién es del local ----------

create or replace function es_staff() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from staff where lower(email) = lower(coalesce(auth.jwt() ->> 'email', '')));
$$;


-- ---------- Seguridad (RLS) ----------
-- Los clientes solo pueden LEER la carta y los ajustes.
-- Todo lo demás lo hacen a través de las funciones de abajo, que controlan los precios.
-- Julia y la cocina (los mails de la tabla staff) pueden ver y cambiar todo.

alter table staff     enable row level security;
alter table config    enable row level security;
alter table menu      enable row level security;
alter table pedidos   enable row level security;
alter table avisos    enable row level security;
alter table mesas     enable row level security;
alter table opiniones enable row level security;

drop policy if exists "leer config"  on config;
drop policy if exists "staff config" on config;
drop policy if exists "leer menu"    on menu;
drop policy if exists "staff menu"   on menu;
drop policy if exists "staff pedidos"   on pedidos;
drop policy if exists "staff avisos"    on avisos;
drop policy if exists "staff mesas"     on mesas;
drop policy if exists "staff opiniones" on opiniones;
drop policy if exists "staff staff"     on staff;

create policy "leer config"  on config for select using (true);
create policy "staff config" on config for all to authenticated using (es_staff()) with check (es_staff());
create policy "leer menu"    on menu   for select using (true);
create policy "staff menu"   on menu   for all to authenticated using (es_staff()) with check (es_staff());
create policy "staff pedidos"   on pedidos   for all to authenticated using (es_staff()) with check (es_staff());
create policy "staff avisos"    on avisos    for all to authenticated using (es_staff()) with check (es_staff());
create policy "staff mesas"     on mesas     for all to authenticated using (es_staff()) with check (es_staff());
create policy "staff opiniones" on opiniones for all to authenticated using (es_staff()) with check (es_staff());
create policy "staff staff"     on staff     for select to authenticated using (es_staff());

grant select on config, menu to anon, authenticated;
grant select, insert, update, delete on config, menu, pedidos, avisos, mesas, opiniones to authenticated;
grant select on staff to authenticated;


-- ---------- Funciones ----------

-- ¿Está abierto ahora? (hora de Mendoza, según config.horarios en minutos: [[660,900],[1140,1440]])
create or replace function abierto_ahora() returns boolean
language sql stable security definer set search_path = public as $$
  with ahora as (
    select extract(hour from now() at time zone 'America/Argentina/Mendoza') * 60
         + extract(minute from now() at time zone 'America/Argentina/Mendoza') as m
  )
  select coalesce(bool_or(ahora.m >= (h ->> 0)::int and ahora.m < (h ->> 1)::int), false)
  from ahora, config, jsonb_array_elements(config.v) h
  where config.k = 'horarios';
$$;

-- El cliente crea un pedido. Los precios se calculan acá con la carta, no se confía en el celular.
create or replace function crear_pedido(
  p_tipo text, p_mesa int, p_cliente jsonb, p_items jsonb,
  p_zona int, p_pago text, p_nota text default ''
) returns json
language plpgsql security definer set search_path = public as $$
declare
  it jsonb; m menu%rowtype; g jsonb; ch jsonb;
  gi int; q int; unit int; tot int := 0; env int := 0; minimo int;
  items_out jsonb := '[]'::jsonb; zonas jsonb; zona_n text; r pedidos%rowtype;
begin
  if p_tipo not in ('mesa','del','ret') then raise exception 'Tipo de pedido inválido'; end if;
  if p_tipo = 'mesa' and not exists (select 1 from mesas where n = p_mesa) then raise exception 'Mesa inválida'; end if;
  if p_pago not in ('mp','tr','ef') then raise exception 'Forma de pago inválida'; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array'
     or jsonb_array_length(p_items) = 0 or jsonb_array_length(p_items) > 40 then
    raise exception 'El pedido está vacío';
  end if;

  for it in select * from jsonb_array_elements(p_items) loop
    select * into m from menu where id = it ->> 'id';
    if not found then raise exception 'Hay un plato que ya no está en la carta'; end if;
    if not m.disponible then raise exception '% no está disponible ahora', m.nombre; end if;
    q := greatest(1, least(50, coalesce((it ->> 'q')::int, 1)));
    unit := m.precio; gi := 0;
    for g in select * from jsonb_array_elements(m.opciones) loop
      select c into ch from jsonb_array_elements(g -> 'ch') c where c ->> 0 = (it -> 'ops' ->> gi) limit 1;
      if ch is null then raise exception 'Falta elegir una opción en %', m.nombre; end if;
      unit := unit + (ch ->> 1)::int; gi := gi + 1;
    end loop;
    tot := tot + unit * q;
    items_out := items_out || jsonb_build_object(
      'id', m.id, 'n', m.nombre, 'ops', coalesce(it -> 'ops', '[]'::jsonb),
      'unit', unit, 'q', q, 'note', left(coalesce(it ->> 'note', ''), 120));
  end loop;

  if p_tipo = 'del' then
    select v into zonas from config where k = 'zonas';
    if zonas -> p_zona is null then raise exception 'Elegí una zona de envío'; end if;
    env := (zonas -> p_zona ->> 1)::int;
    zona_n := zonas -> p_zona ->> 0;
    select (v #>> '{}')::int into minimo from config where k = 'minimo_delivery';
    if tot < coalesce(minimo, 0) then raise exception 'El pedido no llega al mínimo para delivery'; end if;
    if coalesce(trim(p_cliente ->> 'dir'), '') = '' then raise exception 'Falta la dirección'; end if;
  end if;
  if p_tipo <> 'mesa' and coalesce(trim(p_cliente ->> 'nom'), '') = '' then raise exception 'Falta el nombre'; end if;

  insert into pedidos (tipo, mesa, cliente, items, envio, total, pago_metodo, fuera_horario, nota)
  values (
    p_tipo,
    case when p_tipo = 'mesa' then p_mesa end,
    jsonb_build_object('nom', left(coalesce(p_cliente ->> 'nom', ''), 60),
                       'dir', left(coalesce(p_cliente ->> 'dir', ''), 160),
                       'zona', zona_n),
    items_out, env, tot + env, p_pago, not abierto_ahora(), left(coalesce(p_nota, ''), 300))
  returning * into r;

  return json_build_object('id', r.id, 'num', r.num, 'total', r.total);
end $$;

-- El cliente de delivery sigue sus pedidos (solo los que tiene guardados en su celular)
create or replace function ver_pedidos(p_ids uuid[]) returns json
language sql stable security definer set search_path = public as $$
  select coalesce(json_agg(json_build_object(
           'id', id, 'num', num, 'creado', creado, 'tipo', tipo, 'estado', estado,
           'total', total, 'pago_metodo', pago_metodo, 'pago_ok', pago_ok,
           'dir', cliente ->> 'dir') order by creado), '[]'::json)
  from pedidos
  where id = any (p_ids[1:10]) and creado > now() - interval '1 day';
$$;

-- Lo que ve el cliente sentado en una mesa
create or replace function estado_mesa(p_mesa int) returns json
language sql stable security definer set search_path = public as $$
  select json_build_object(
    'pedidos', (select coalesce(json_agg(json_build_object(
                  'id', id, 'num', num, 'creado', creado, 'estado', estado,
                  'total', total, 'items', items) order by creado), '[]'::json)
                from pedidos where tipo = 'mesa' and mesa = p_mesa and not pagado and estado <> 'cancelado'),
    'cuenta',    (select cuenta from mesas where n = p_mesa),
    'calificar', (select calificar from mesas where n = p_mesa),
    'llamando',  exists (select 1 from avisos where mesa = p_mesa and tipo = 'moza' and not hecho));
$$;

create or replace function llamar_moza(p_mesa int) returns void
language sql security definer set search_path = public as $$
  insert into avisos (mesa, tipo)
  select p_mesa, 'moza'
  where exists (select 1 from mesas where n = p_mesa)
    and not exists (select 1 from avisos where mesa = p_mesa and tipo = 'moza' and not hecho);
$$;

create or replace function pedir_cuenta(p_mesa int, p_metodo text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if p_metodo not in ('Efectivo','Transferencia','Mercado Pago') then raise exception 'Forma de pago inválida'; end if;
  update mesas set cuenta = p_metodo where n = p_mesa;
  update avisos set detalle = p_metodo where mesa = p_mesa and tipo = 'cuenta' and not hecho;
  insert into avisos (mesa, tipo, detalle)
  select p_mesa, 'cuenta', p_metodo
  where exists (select 1 from mesas where n = p_mesa)
    and not exists (select 1 from avisos where mesa = p_mesa and tipo = 'cuenta' and not hecho);
end $$;

-- Calificar (o saltear, con p_estrellas null). Solo sirve si la mesa recién se cobró.
create or replace function calificar(p_mesa int, p_estrellas int, p_etiquetas text[], p_comentario text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from mesas where n = p_mesa and calificar) then return; end if;
  if p_estrellas between 1 and 5 then
    insert into opiniones (mesa, estrellas, etiquetas, comentario)
    values (p_mesa, p_estrellas, coalesce(p_etiquetas[1:5], '{}'), left(coalesce(p_comentario, ''), 300));
  end if;
  update mesas set calificar = false where n = p_mesa;
end $$;

-- Julia cobra una mesa: cierra sus pedidos y le muestra la calificación al cliente
create or replace function cobrar_mesa(p_mesa int) returns void
language plpgsql security invoker set search_path = public as $$
begin
  if not es_staff() then raise exception 'No autorizado'; end if;
  update pedidos set pagado = true, pago_ok = true,
         estado = case when estado in ('entregado','cancelado') then estado else 'entregado' end
   where tipo = 'mesa' and mesa = p_mesa and not pagado;
  update mesas set cuenta = null, calificar = true where n = p_mesa;
  update avisos set hecho = true where mesa = p_mesa and not hecho;
end $$;

revoke execute on function cobrar_mesa(int) from public, anon;
grant  execute on function cobrar_mesa(int) to authenticated;
grant  execute on function crear_pedido(text,int,jsonb,jsonb,int,text,text),
                           ver_pedidos(uuid[]), estado_mesa(int), llamar_moza(int),
                           pedir_cuenta(int,text), calificar(int,int,text[],text),
                           abierto_ahora(), es_staff()
       to anon, authenticated;


-- ---------- Tiempo real (para que la cocina y el panel se actualicen solos) ----------
do $$
declare t text;
begin
  foreach t in array array['pedidos','avisos','mesas','menu','config'] loop
    begin
      execute format('alter publication supabase_realtime add table %I', t);
    exception when duplicate_object then null;
              when undefined_object then raise notice 'No existe la publicación supabase_realtime';
    end;
  end loop;
end $$;


-- ---------- Datos iniciales (solo si todavía no existen) ----------

insert into config (k, v) values
  ('alias',           '"DONA.JULIA.MP"'),
  ('titular',         '"Doña Julia Comidas"'),
  ('whatsapp',        '"5492617092287"'),
  ('minimo_delivery', '8000'),
  ('zonas',           '[["Hasta 2 km",1500],["De 2 a 4 km",2500],["De 4 a 6 km",3500]]'),
  ('horarios',        '[[660,900],[1140,1440]]'),
  ('mesas',           '6')
on conflict (k) do nothing;

insert into menu (id, cat, nombre, descr, precio, opciones, orden) values
 ('cost','Platos caseros','Costeletas con guarnición','Con arroz o fideos, y papas o ensalada.',8000,'[{"t":"Guarnición","ch":[["Arroz",0],["Fideos",0]]},{"t":"Y además","ch":[["Papas fritas",0],["Ensalada",0]]}]',1),
 ('mila','Platos caseros','Milanesa con guarnición','Con papas fritas o ensalada.',8000,'[{"t":"Guarnición","ch":[["Papas fritas",0],["Ensalada",0]]}]',2),
 ('milan','Platos caseros','Milanesa napolitana','Con puré, papas fritas o ensalada.',8000,'[{"t":"Guarnición","ch":[["Puré de papas",0],["Papas fritas",0],["Ensalada",0]]}]',3),
 ('bife','Platos caseros','Bife borracho','Con su porción de papas fritas y huevo frito.',8000,'[]',4),
 ('aji','Platos caseros','Ají de fideos','Con ensalada.',8000,'[]',5),
 ('polloap','Platos caseros','Pollo con arroz y papa','',8000,'[]',6),
 ('picante','Platos caseros','Picante de pollo','',8000,'[]',7),
 ('fidbol','Platos caseros','Fideos con boloñesa','',8000,'[]',8),
 ('broaster','Platos caseros','Pollo a la broaster','Con bombas de papa y ensalada.',8000,'[]',9),
 ('muzza','Pizzas','Muzza','',10000,'[]',10),
 ('morron','Pizzas','Especial con morrón','',13000,'[]',11),
 ('fugazza','Pizzas','Fugazza','',13000,'[]',12),
 ('cebolla','Pizzas','Con cebolla caramelizada','',13000,'[]',13),
 ('napo','Pizzas','Napolitana','',13000,'[]',14),
 ('huevo','Pizzas','Especial con huevo frito','',15000,'[]',15),
 ('empc','Empanadas','Empanadas de carne','La docena.',10000,'[]',16),
 ('empjq','Empanadas','Empanadas de jamón y queso','La docena.',12000,'[]',17),
 ('lomo','Lomos','Lomo','Elegí el tamaño: 25 o 30 cm.',13000,'[{"t":"Tamaño","ch":[["25 cm",0],["30 cm",2000]]}]',18),
 ('hchica','Hamburguesas','Hamburguesa chica rellena','',7000,'[]',19),
 ('hgrande','Hamburguesas','Hamburguesa grande completa','',10000,'[]',20),
 ('pmed','Papas','Papas fritas medianas','',4000,'[]',21),
 ('pgr','Papas','Papas fritas grandes','',5000,'[]',22),
 ('salchi','Papas','Salchipapa grande','',6000,'[]',23),
 ('pesp','Papas','Papa especial','Con jamón, queso y huevo.',7000,'[]',24),
 ('pancho','Panchos','Pancho con poncho','Con una feta de jamón y una de queso.',2500,'[]',25),
 ('panchop','Panchos','Pancho con lluvia de papas','',2000,'[]',26)
on conflict (id) do nothing;
