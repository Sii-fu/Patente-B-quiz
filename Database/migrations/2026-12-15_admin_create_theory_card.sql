-- Lets the admin app create a new theory card that can hold quiz questions.
--
-- A card's questions live in a subtopic (questions.subtopic_id), and the card
-- points to it through theory_cards.subtopic_id. The older
-- func_admin_upsert_theory_card only inserts the card, leaving it without a
-- subtopic, so no questions could be added to it. This function creates both
-- in one transaction.
--
-- Card ids follow the existing "chapter * 100 + number" pattern (card 25.3 has
-- id 2503) because the app shows `id % 100` as the card number.
--
-- Run once in the Supabase SQL editor.

CREATE OR REPLACE FUNCTION public.admin_create_theory_card_secure(
  p_chapter_id bigint,
  p_title_it text,
  p_title_en text DEFAULT NULL,
  p_title_bn text DEFAULT NULL,
  p_text_it text DEFAULT '',
  p_text_en text DEFAULT NULL,
  p_text_bn text DEFAULT NULL,
  p_image_url text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_topic_id bigint;
  v_card_id bigint;
  v_subtopic_id bigint;
  v_order integer;
BEGIN
  PERFORM public.assert_is_admin();

  IF coalesce(trim(p_title_it), '') = '' THEN
    RAISE EXCEPTION 'Italian title is required.' USING ERRCODE = '22023';
  END IF;

  SELECT related_quiz_topic_id INTO v_topic_id
  FROM public.theory_chapters
  WHERE id = p_chapter_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Chapter % not found.', p_chapter_id USING ERRCODE = 'P0002';
  END IF;

  -- Serialise card creation per chapter so two admins can't pick the same id.
  PERFORM pg_advisory_xact_lock(hashtext('theory_card_chapter_' || p_chapter_id));

  -- Next free number in this chapter's id block (chapter*100 + 1 .. +99).
  SELECT coalesce(max(id), p_chapter_id * 100) + 1 INTO v_card_id
  FROM public.theory_cards
  WHERE id > p_chapter_id * 100 AND id < (p_chapter_id + 1) * 100;

  IF v_card_id >= (p_chapter_id + 1) * 100 THEN
    RAISE EXCEPTION 'Chapter % already has 99 cards.', p_chapter_id;
  END IF;

  SELECT coalesce(max(display_order), 0) + 1 INTO v_order
  FROM public.theory_cards
  WHERE chapter_id = p_chapter_id;

  INSERT INTO public.subtopics (topic_id, name_it, name_en, name_bn, display_order)
  VALUES (v_topic_id, p_title_it, p_title_en, p_title_bn, v_order)
  RETURNING id INTO v_subtopic_id;

  INSERT INTO public.theory_cards (
    id, chapter_id, subtopic_id,
    title_it, title_en, title_bn,
    text_it, text_en, text_bn,
    image_url, display_order
  )
  OVERRIDING SYSTEM VALUE
  VALUES (
    v_card_id, p_chapter_id, v_subtopic_id,
    p_title_it, p_title_en, p_title_bn,
    coalesce(p_text_it, ''), p_text_en, p_text_bn,
    p_image_url, v_order
  );

  RETURN jsonb_build_object('card_id', v_card_id, 'subtopic_id', v_subtopic_id);
END;
$function$;

REVOKE ALL ON FUNCTION public.admin_create_theory_card_secure(bigint, text, text, text, text, text, text, text) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.admin_create_theory_card_secure(bigint, text, text, text, text, text, text, text) TO authenticated;
