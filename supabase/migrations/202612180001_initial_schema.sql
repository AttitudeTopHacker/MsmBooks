-- MsmBooks Initial Database Schema, Triggers, RLS Policies, and Atomic Glossary Merge RPC
-- Organization: msm.movin 2022
-- Run this migration in your Supabase SQL Editor (or via `supabase db push`).

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- ============================================================================
-- 1. Tables
-- ============================================================================

CREATE TABLE IF NOT EXISTS public.books (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_id UUID NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE CASCADE,
  owner_name TEXT,
  title_urdu TEXT,
  title_hindi TEXT NOT NULL CHECK (char_length(trim(title_hindi)) > 0),
  status TEXT NOT NULL DEFAULT 'draft' CHECK (status IN ('draft', 'published')),
  total_pages INTEGER NOT NULL DEFAULT 0 CHECK (total_pages >= 0),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE public.books
  ADD COLUMN IF NOT EXISTS owner_name TEXT;

CREATE OR REPLACE FUNCTION public.populate_book_owner_name()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
DECLARE
  resolved_name TEXT;
BEGIN
  IF NEW.owner_name IS NULL OR char_length(trim(NEW.owner_name)) = 0 THEN
    SELECT COALESCE(
      NULLIF(trim(raw_user_meta_data ->> 'full_name'), ''),
      NULLIF(trim(raw_user_meta_data ->> 'name'), ''),
      NULLIF(split_part(email, '@', 1), '')
    )
    INTO resolved_name
    FROM auth.users
    WHERE id = NEW.owner_id;

    NEW.owner_name := resolved_name;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_books_populate_owner_name ON public.books;
CREATE TRIGGER trg_books_populate_owner_name
BEFORE INSERT OR UPDATE ON public.books
FOR EACH ROW
EXECUTE FUNCTION public.populate_book_owner_name();

CREATE INDEX IF NOT EXISTS idx_books_status_updated_at
  ON public.books (status, updated_at DESC);

CREATE INDEX IF NOT EXISTS idx_books_owner_updated_at
  ON public.books (owner_id, updated_at DESC);

CREATE TABLE IF NOT EXISTS public.pages (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  book_id UUID NOT NULL REFERENCES public.books(id) ON DELETE CASCADE,
  page_number INTEGER NOT NULL CHECK (page_number >= 1),
  lines JSONB NOT NULL DEFAULT '[]'::jsonb,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT uq_pages_book_page_number UNIQUE (book_id, page_number),
  CONSTRAINT chk_pages_lines_is_array CHECK (jsonb_typeof(lines) = 'array')
);

CREATE INDEX IF NOT EXISTS idx_pages_book_page_number
  ON public.pages (book_id, page_number);

CREATE INDEX IF NOT EXISTS idx_pages_book_updated_at
  ON public.pages (book_id, updated_at);

CREATE TABLE IF NOT EXISTS public.word_meanings (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  word TEXT NOT NULL CHECK (char_length(trim(word)) > 0),
  search_key TEXT NOT NULL UNIQUE CHECK (char_length(trim(search_key)) > 0),
  is_phrase BOOLEAN NOT NULL DEFAULT false,
  related_words TEXT[] NOT NULL DEFAULT '{}'::TEXT[],
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_word_meanings_search_key
  ON public.word_meanings (search_key);

CREATE INDEX IF NOT EXISTS idx_word_meanings_updated_at
  ON public.word_meanings (updated_at);

-- ============================================================================
-- 2. Triggers (updated_at + automatic books.total_pages synchronization)
-- ============================================================================

CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.updated_at := now();
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_books_set_updated_at ON public.books;
CREATE TRIGGER trg_books_set_updated_at
  BEFORE UPDATE ON public.books
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

DROP TRIGGER IF EXISTS trg_pages_set_updated_at ON public.pages;
CREATE TRIGGER trg_pages_set_updated_at
  BEFORE UPDATE ON public.pages
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

DROP TRIGGER IF EXISTS trg_word_meanings_set_updated_at ON public.word_meanings;
CREATE TRIGGER trg_word_meanings_set_updated_at
  BEFORE UPDATE ON public.word_meanings
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

CREATE OR REPLACE FUNCTION public.handle_pages_change()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_book_id UUID;
BEGIN
  IF TG_OP = 'DELETE' THEN
    v_book_id := OLD.book_id;
  ELSE
    v_book_id := NEW.book_id;
  END IF;

  UPDATE public.books
  SET
    total_pages = (
      SELECT COUNT(*)::INTEGER
      FROM public.pages
      WHERE book_id = v_book_id
    ),
    updated_at = now()
  WHERE id = v_book_id;

  IF TG_OP = 'UPDATE' AND OLD.book_id IS DISTINCT FROM NEW.book_id THEN
    UPDATE public.books
    SET
      total_pages = (
        SELECT COUNT(*)::INTEGER
        FROM public.pages
        WHERE book_id = OLD.book_id
      ),
      updated_at = now()
    WHERE id = OLD.book_id;
  END IF;

  RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_pages_sync_book_stats ON public.pages;
CREATE TRIGGER trg_pages_sync_book_stats
  AFTER INSERT OR UPDATE OR DELETE ON public.pages
  FOR EACH ROW
  EXECUTE FUNCTION public.handle_pages_change();

-- ============================================================================
-- 3. Row Level Security (RLS)
-- ============================================================================

ALTER TABLE public.books ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pages ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.word_meanings ENABLE ROW LEVEL SECURITY;

-- Books policies
DROP POLICY IF EXISTS books_select_public_or_owner ON public.books;
CREATE POLICY books_select_public_or_owner
  ON public.books
  FOR SELECT
  USING (status = 'published' OR owner_id = auth.uid());

DROP POLICY IF EXISTS books_insert_owner ON public.books;
CREATE POLICY books_insert_owner
  ON public.books
  FOR INSERT
  TO authenticated
  WITH CHECK (owner_id = auth.uid());

DROP POLICY IF EXISTS books_update_owner ON public.books;
CREATE POLICY books_update_owner
  ON public.books
  FOR UPDATE
  TO authenticated
  USING (owner_id = auth.uid())
  WITH CHECK (owner_id = auth.uid());

DROP POLICY IF EXISTS books_delete_owner ON public.books;
CREATE POLICY books_delete_owner
  ON public.books
  FOR DELETE
  TO authenticated
  USING (owner_id = auth.uid());

-- Pages policies
DROP POLICY IF EXISTS pages_select_public_or_owner ON public.pages;
CREATE POLICY pages_select_public_or_owner
  ON public.pages
  FOR SELECT
  USING (
    EXISTS (
      SELECT 1
      FROM public.books b
      WHERE b.id = pages.book_id
        AND (b.status = 'published' OR b.owner_id = auth.uid())
    )
  );

DROP POLICY IF EXISTS pages_insert_owner ON public.pages;
CREATE POLICY pages_insert_owner
  ON public.pages
  FOR INSERT
  TO authenticated
  WITH CHECK (
    EXISTS (
      SELECT 1
      FROM public.books b
      WHERE b.id = pages.book_id
        AND b.owner_id = auth.uid()
    )
  );

DROP POLICY IF EXISTS pages_update_owner ON public.pages;
CREATE POLICY pages_update_owner
  ON public.pages
  FOR UPDATE
  TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.books b
      WHERE b.id = pages.book_id
        AND b.owner_id = auth.uid()
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1
      FROM public.books b
      WHERE b.id = pages.book_id
        AND b.owner_id = auth.uid()
    )
  );

DROP POLICY IF EXISTS pages_delete_owner ON public.pages;
CREATE POLICY pages_delete_owner
  ON public.pages
  FOR DELETE
  TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.books b
      WHERE b.id = pages.book_id
        AND b.owner_id = auth.uid()
    )
  );

-- Word meanings (Centralized Glossary) policies
DROP POLICY IF EXISTS word_meanings_select_all ON public.word_meanings;
CREATE POLICY word_meanings_select_all
  ON public.word_meanings
  FOR SELECT
  USING (true);

DROP POLICY IF EXISTS word_meanings_insert_authenticated ON public.word_meanings;
CREATE POLICY word_meanings_insert_authenticated
  ON public.word_meanings
  FOR INSERT
  TO authenticated
  WITH CHECK (auth.uid() IS NOT NULL);

DROP POLICY IF EXISTS word_meanings_update_authenticated ON public.word_meanings;
CREATE POLICY word_meanings_update_authenticated
  ON public.word_meanings
  FOR UPDATE
  TO authenticated
  USING (auth.uid() IS NOT NULL)
  WITH CHECK (auth.uid() IS NOT NULL);

-- ============================================================================
-- 4. Atomic Glossary Upsert + Set Merge RPC
-- ============================================================================

CREATE OR REPLACE FUNCTION public.upsert_word_meanings(entries JSONB)
RETURNS SETOF public.word_meanings
LANGUAGE sql
SECURITY INVOKER
SET search_path = public
AS $$
  WITH normalized AS (
    SELECT
      trim(e.search_key) AS search_key,
      (ARRAY_AGG(trim(e.word)))[1] AS word,
      bool_or(COALESCE(e.is_phrase, position(' ' in trim(e.word)) > 0)) AS is_phrase,
      ARRAY_AGG(DISTINCT trim(rw)) FILTER (WHERE trim(rw) <> '') AS related_words
    FROM jsonb_to_recordset(COALESCE(entries, '[]'::jsonb)) AS e(
      word TEXT,
      search_key TEXT,
      is_phrase BOOLEAN,
      related_words JSONB
    )
    LEFT JOIN LATERAL jsonb_array_elements_text(COALESCE(e.related_words, '[]'::jsonb)) AS rw ON true
    WHERE trim(COALESCE(e.word, '')) <> ''
      AND trim(COALESCE(e.search_key, '')) <> ''
    GROUP BY trim(e.search_key)
  )
  INSERT INTO public.word_meanings (word, search_key, is_phrase, related_words)
  SELECT
    word,
    search_key,
    is_phrase,
    COALESCE(related_words, '{}'::TEXT[])
  FROM normalized
  ON CONFLICT (search_key) DO UPDATE
  SET
    word = COALESCE(NULLIF(trim(public.word_meanings.word), ''), EXCLUDED.word),
    is_phrase = public.word_meanings.is_phrase OR EXCLUDED.is_phrase,
    related_words = COALESCE(
      (
        SELECT ARRAY_AGG(DISTINCT item)
        FROM unnest(public.word_meanings.related_words || EXCLUDED.related_words) AS item
        WHERE trim(item) <> ''
      ),
      '{}'::TEXT[]
    ),
    updated_at = now()
  RETURNING *;
$$;

REVOKE ALL ON FUNCTION public.upsert_word_meanings(JSONB) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.upsert_word_meanings(JSONB) FROM anon;
GRANT EXECUTE ON FUNCTION public.upsert_word_meanings(JSONB) TO authenticated;
