-- pgTAP — 0131 운영 콘솔 파트너팀 톡: 권한 · 지난 분 · 기다린 분 · 목록(크리에이터 · 정렬) · 대화(방 없는 크리에이터 · 읽음) · 배지 숫자
--   로컬 DB 에 다른 대화가 있어도 맞게 — 배지 숫자는 픽스처를 넣기 전 값과의 차이로 본다
begin;
select plan(33);

-- 권한 — service_role 만
select function_privs_are('public', f, a::text[], 'anon', '{}'::text[], 'anon 은 ' || f || ' 불가')
  from (values ('myr_app_admin_partner_threads', '{boolean,timestamptz}'), ('myr_app_admin_partner_talk', '{uuid,boolean,timestamptz}'), ('myr_app_admin_partner_counts', '{timestamptz}')) v(f, a);
select function_privs_are('public', f, a::text[], 'authenticated', '{}'::text[], 'authenticated 는 ' || f || ' 불가')
  from (values ('myr_app_admin_partner_threads', '{boolean,timestamptz}'), ('myr_app_admin_partner_talk', '{uuid,boolean,timestamptz}'), ('myr_app_admin_partner_counts', '{timestamptz}')) v(f, a);
select function_privs_are('public', f, a::text[], 'service_role', '{EXECUTE}'::text[], 'service_role 은 ' || f || ' 가능')
  from (values ('myr_app_admin_partner_threads', '{boolean,timestamptz}'), ('myr_app_admin_partner_talk', '{uuid,boolean,timestamptz}'), ('myr_app_admin_partner_counts', '{timestamptz}')) v(f, a);

-- 지난 분
select is(public.myr_minutes_since('2026-12-10 09:00+09', '2026-12-10 12:00+09'), 180, '지난 분 — 3시간 180');
select is(public.myr_minutes_since('2026-12-10 12:00:59+09', '2026-12-10 12:01:58+09'), 0, '1분이 안 되면 0(내림)');
select is(public.myr_minutes_since('2026-12-10 13:00+09', '2026-12-10 12:00+09'), 0, '앞 시각이면 0');
select is(public.myr_minutes_since(null, now()), null, '시각이 없으면 null');

create temp table _before as select public.myr_app_admin_partner_counts('2026-12-10 12:00+09') as c;

-- 픽스처 — 답할 차례 2(최근 · 오래됨) · 운영이 답한 방 1 · 대화 없는 크리에이터 1
insert into public.sellers (id, name, handle, platform, avatar_url, active)
values ('00000000-0000-4000-8000-0000000f3101', '톡 최근', '@pgtap.talk1', 'instagram', 'https://cdn.example/a.jpg', true),
       ('00000000-0000-4000-8000-0000000f3102', '톡 답함', '@pgtap.talk2', 'youtube', null, true),
       ('00000000-0000-4000-8000-0000000f3103', '톡 없음', '@pgtap.talk3', 'instagram', null, true),
       ('00000000-0000-4000-8000-0000000f3104', '톡 오래', '@pgtap.talk4', 'tiktok', null, true);
insert into public.myr_partner_messages (seller_id, sender, body, created_at)
values ('00000000-0000-4000-8000-0000000f3101', 'seller', '문자를 못 받았어요', '2026-12-10 08:59+09'),
       ('00000000-0000-4000-8000-0000000f3101', 'seller', '스팸함에도 없어요', '2026-12-10 09:00+09'),
       ('00000000-0000-4000-8000-0000000f3102', 'seller', '할인율을 바꾸고 싶어요', '2026-12-09 09:00+09'),
       ('00000000-0000-4000-8000-0000000f3102', 'admin', '새 링크를 만들어 주세요', '2026-12-09 10:00+09'),
       ('00000000-0000-4000-8000-0000000f3104', 'seller', '정산은 언제 되나요', '2026-12-08 12:00+09');
insert into public.myr_partner_threads (seller_id, last_sender, last_preview, last_message_at, seller_read_at, admin_read_at)
values ('00000000-0000-4000-8000-0000000f3101', 'seller', '스팸함에도 없어요', '2026-12-10 09:00+09', '2026-12-10 09:00+09', null),
       ('00000000-0000-4000-8000-0000000f3102', 'admin', '새 링크를 만들어 주세요', '2026-12-09 10:00+09', null, '2026-12-09 10:00+09'),
       ('00000000-0000-4000-8000-0000000f3104', 'seller', '정산은 언제 되나요', '2026-12-08 12:00+09', '2026-12-08 12:00+09', null);

create function pg_temp.th() returns jsonb language sql as $$ select public.myr_app_admin_partner_threads(false, '2026-12-10 12:00+09') $$;
create function pg_temp.row_of(seller uuid) returns jsonb language sql as $$ select e from jsonb_array_elements(pg_temp.th()) e where (e ->> 'seller_id')::uuid = seller $$;

-- 기다린 분 — 답할 차례만
select is(public.myr_partner_wait_mins(t, '2026-12-10 12:00+09'), 180, '답할 차례 — 마지막 메시지부터 180분')
  from public.myr_partner_threads t where t.seller_id = '00000000-0000-4000-8000-0000000f3101';
select is(public.myr_partner_wait_mins(t, '2026-12-10 12:00+09'), null, '운영이 답한 방은 기다린 분 없음')
  from public.myr_partner_threads t where t.seller_id = '00000000-0000-4000-8000-0000000f3102';

-- 목록
select is(pg_temp.row_of('00000000-0000-4000-8000-0000000f3101') - 'last_message_at',
          '{"name": "톡 최근", "handle": "@pgtap.talk1", "seller": {"id": "00000000-0000-4000-8000-0000000f3101", "name": "톡 최근", "handle": "@pgtap.talk1", "platform": "instagram", "avatar_url": "https://cdn.example/a.jpg"}, "unread": 2, "waiting": true, "seller_id": "00000000-0000-4000-8000-0000000f3101", "wait_mins": 180, "last_sender": "seller", "last_preview": "스팸함에도 없어요"}'::jsonb,
          '목록 줄 — 크리에이터 · 답할 차례 · 기다린 분 · 운영 안 읽음 2');
select is(pg_temp.row_of('00000000-0000-4000-8000-0000000f3104') ->> 'wait_mins', '2880', '이틀 기다린 방 2880분');
select is(pg_temp.row_of('00000000-0000-4000-8000-0000000f3102') -> 'wait_mins', 'null'::jsonb, '운영이 답한 방 — 기다린 분 null');
select is(pg_temp.row_of('00000000-0000-4000-8000-0000000f3103'), null, '대화가 없는 크리에이터는 목록에 없다');
select is((select jsonb_agg(e ->> 'handle' order by n) from jsonb_array_elements(pg_temp.th()) with ordinality x(e, n) where e ->> 'handle' like '@pgtap.talk%'),
          '["@pgtap.talk1", "@pgtap.talk4", "@pgtap.talk2"]'::jsonb, '정렬 — 답할 차례 먼저(최근 순) · 운영이 답한 방 아래');
select is((select count(*)::int from jsonb_array_elements(public.myr_app_admin_partner_threads(true, '2026-12-10 12:00+09')) e where e ->> 'handle' like '@pgtap.talk%'), 2, '답할 차례 탭 — 2개');

-- 대화
select is(public.myr_app_admin_partner_talk('00000000-0000-4000-8000-0000000000ff', false), '{"ok": false, "code": "NOT_FOUND"}'::jsonb, '대화 — 없는 크리에이터 NOT_FOUND');
select is(public.myr_app_admin_partner_talk('00000000-0000-4000-8000-0000000f3103', false, '2026-12-10 12:00+09') - 'seller',
          '{"ok": true, "unread": 0, "waiting": false, "messages": [], "wait_mins": null, "last_sender": null}'::jsonb, '대화가 없는 크리에이터도 연다(먼저 말 걸기)');
select is(public.myr_app_admin_partner_talk('00000000-0000-4000-8000-0000000f3103', false) #>> '{seller,name}', '톡 없음', '대화 머리 — 크리에이터 이름');
select is((select count(*)::int from public.myr_partner_threads where seller_id = '00000000-0000-4000-8000-0000000f3103'), 0, '읽음 표시 없이 열면 방을 만들지 않는다');
select is(public.myr_app_admin_partner_talk('00000000-0000-4000-8000-0000000f3101', false, '2026-12-10 12:00+09') - 'messages' - 'seller',
          '{"ok": true, "unread": 2, "waiting": true, "wait_mins": 180, "last_sender": "seller"}'::jsonb, '대화 — 답할 차례 · 180분 · 읽음 표시 안 함');
select is(jsonb_array_length(public.myr_app_admin_partner_talk('00000000-0000-4000-8000-0000000f3101', false) -> 'messages'), 2, '대화 — 메시지 2개');

-- 배지 숫자 — 목록과 같은 판정(차이로 본다)
create temp table _after as select public.myr_app_admin_partner_counts('2026-12-10 12:00+09') as c;
select is(((select c from _after) ->> 'waiting')::int - ((select c from _before) ->> 'waiting')::int, 2, '배지 — 답할 차례 +2');
select is(((select c from _after) ->> 'total')::int - ((select c from _before) ->> 'total')::int, 3, '전체 +3(대화 없는 크리에이터 제외)');
select is(((select c from _after) ->> 'oldest_wait_mins')::int, greatest(coalesce(((select c from _before) ->> 'oldest_wait_mins')::int, 0), 2880), '가장 오래 기다린 분');

-- 열면 운영 읽음 — 읽은 시각이 찍힌다(픽스처 메시지가 트랜잭션 now() 보다 뒤라 안 읽음 수는 0125 테스트가 본다) · 답할 차례는 그대로(답장해야 빠진다)
select is(public.myr_app_admin_partner_talk('00000000-0000-4000-8000-0000000f3101', true, '2026-12-10 12:00+09') ->> 'ok', 'true', '열기(읽음 표시)');
select is((select admin_read_at from public.myr_partner_threads where seller_id = '00000000-0000-4000-8000-0000000f3101'), now(), '열면 운영 읽은 시각이 찍힌다');
select is(pg_temp.row_of('00000000-0000-4000-8000-0000000f3101') ->> 'waiting', 'true', '읽어도 답할 차례는 그대로');

select * from finish();
rollback;
