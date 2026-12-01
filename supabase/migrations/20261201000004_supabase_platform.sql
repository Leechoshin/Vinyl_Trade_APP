-- =============================================================
-- 4. Supabase 전용 설정: 1분 정기 작업, 실시간 구독, 사진 저장소
-- (로컬 테스트에서는 이 파일을 건너뜁니다)
-- =============================================================

-- 1분마다 경매 마감, 결제 기한, 발송·구매확정 기한 처리
create extension if not exists pg_cron;
select cron.schedule('vinyl-scheduled-jobs', '* * * * *', $$select public.run_scheduled_jobs()$$);

-- 앱이 실시간으로 받을 테이블 (현재가, 알림). 입찰 기록은 현재가가 바뀔 때 다시 불러옵니다.
alter publication supabase_realtime add table public.auctions, public.notifications;

-- 사진·영상 저장소. 경로 규칙: {user_id}/{파일명}
insert into storage.buckets (id, name, public)
values ('record-photos', 'record-photos', true),
       ('refund-evidence', 'refund-evidence', false)
on conflict (id) do nothing;

create policy "record photos: anyone can view"
  on storage.objects for select using (bucket_id = 'record-photos');
create policy "record photos: upload to own folder"
  on storage.objects for insert to authenticated
  with check (bucket_id = 'record-photos' and (storage.foldername(name))[1] = auth.uid()::text);

create policy "refund evidence: upload to own folder"
  on storage.objects for insert to authenticated
  with check (bucket_id = 'refund-evidence' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "refund evidence: owner and admin can view"
  on storage.objects for select to authenticated
  using (bucket_id = 'refund-evidence'
         and ((storage.foldername(name))[1] = auth.uid()::text
              or public.is_admin()
              or exists (select 1 from public.refund_requests r
                          where r.seller_id = auth.uid() and name = any (r.evidence_paths))));
