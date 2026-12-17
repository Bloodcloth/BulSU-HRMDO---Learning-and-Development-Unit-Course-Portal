CREATE TABLE public.bulsuprofiles (
    id uuid NOT NULL,
    bulsuid text NOT NULL,
    role USER-DEFINED DEFAULT 'student'::userrole NOT NULL,
    surname text NOT NULL,
    firstname text NOT NULL,
    middleinitial text,
    email text NOT NULL,
    section text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE public.certificates (
    id uuid DEFAULT uuid_generate_v4() NOT NULL,
    certificatecode text NOT NULL,
    userid uuid NOT NULL,
    contentid uuid NOT NULL,
    attemptid uuid NOT NULL,
    issuedat timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE public.content (
    id uuid DEFAULT uuid_generate_v4() NOT NULL,
    title text NOT NULL,
    description text,
    youtube_url text NOT NULL,
    youtube_video_id text NOT NULL,
    passingpercentage integer DEFAULT 75 NOT NULL,
    is_published boolean DEFAULT true NOT NULL,
    createdby uuid,
    createdat timestamp with time zone DEFAULT now() NOT NULL,
    updatedat timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE public.questionnaire (
    id uuid DEFAULT uuid_generate_v4() NOT NULL,
    contentid uuid NOT NULL,
    questiontext text NOT NULL,
    optiona text NOT NULL,
    optionb text NOT NULL,
    optionc text NOT NULL,
    optiond text NOT NULL,
    correctoption character(1) NOT NULL,
    orderindex integer DEFAULT 1 NOT NULL,
    createdat timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE public.quizattempts (
    id uuid DEFAULT uuid_generate_v4() NOT NULL,
    userid uuid NOT NULL,
    contentid uuid NOT NULL,
    score integer NOT NULL,
    totalquestions integer NOT NULL,
    percentage numeric(5,2) NOT NULL,
    passed boolean DEFAULT false NOT NULL,
    attemptedat timestamp with time zone DEFAULT now() NOT NULL
);

ALTER TABLE public.bulsuprofiles ADD CONSTRAINT bulsuprofiles_pkey PRIMARY KEY (id);

ALTER TABLE public.bulsuprofiles ADD CONSTRAINT bulsuprofiles_bulsuid_key UNIQUE (bulsuid);

ALTER TABLE public.bulsuprofiles ADD CONSTRAINT bulsuprofiles_email_key UNIQUE (email);

ALTER TABLE public.bulsuprofiles ADD CONSTRAINT bulsuprofiles_id_fkey FOREIGN KEY (id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE public.bulsuprofiles ADD CONSTRAINT chk_valid_bulsu_id_year CHECK (((bulsuid !~ '^(19[0-9]{2}|20[0-9]{2})'::text) OR ((("substring"(bulsuid, '^([0-9]{4})'::text))::integer >= 1904) AND (("substring"(bulsuid, '^([0-9]{4})'::text))::integer <= (EXTRACT(year FROM CURRENT_DATE))::integer))));

ALTER TABLE public.bulsuprofiles ADD CONSTRAINT chk_no_numbers_in_names CHECK (((firstname !~ '[0-9]'::text) AND (surname !~ '[0-9]'::text) AND ((middleinitial IS NULL) OR (middleinitial !~ '[0-9]'::text))));

ALTER TABLE public.certificates ADD CONSTRAINT certificates_pkey PRIMARY KEY (id);

ALTER TABLE public.certificates ADD CONSTRAINT certificates_certificatecode_key UNIQUE (certificatecode);

ALTER TABLE public.certificates ADD CONSTRAINT certificates_userid_contentid_key UNIQUE (userid, contentid);

ALTER TABLE public.certificates ADD CONSTRAINT certificates_userid_fkey FOREIGN KEY (userid) REFERENCES bulsuprofiles(id) ON DELETE CASCADE;

ALTER TABLE public.certificates ADD CONSTRAINT certificates_contentid_fkey FOREIGN KEY (contentid) REFERENCES content(id) ON DELETE CASCADE;

ALTER TABLE public.certificates ADD CONSTRAINT certificates_attemptid_fkey FOREIGN KEY (attemptid) REFERENCES quizattempts(id) ON DELETE CASCADE;

ALTER TABLE public.content ADD CONSTRAINT content_pkey PRIMARY KEY (id);

ALTER TABLE public.content ADD CONSTRAINT content_createdby_fkey FOREIGN KEY (createdby) REFERENCES bulsuprofiles(id) ON DELETE SET NULL;

ALTER TABLE public.content ADD CONSTRAINT content_passingpercentage_check CHECK (((passingpercentage >= 1) AND (passingpercentage <= 100)));

ALTER TABLE public.questionnaire ADD CONSTRAINT questionnaire_contentid_fkey FOREIGN KEY (contentid) REFERENCES content(id) ON DELETE CASCADE;

ALTER TABLE public.questionnaire ADD CONSTRAINT questionnaire_pkey PRIMARY KEY (id);

ALTER TABLE public.questionnaire ADD CONSTRAINT questionnaire_correctoption_check CHECK ((correctoption = ANY (ARRAY['A'::bpchar, 'B'::bpchar, 'C'::bpchar, 'D'::bpchar])));

ALTER TABLE public.quizattempts ADD CONSTRAINT quizattempts_contentid_fkey FOREIGN KEY (contentid) REFERENCES content(id) ON DELETE CASCADE;

ALTER TABLE public.quizattempts ADD CONSTRAINT quizattempts_pkey PRIMARY KEY (id);

ALTER TABLE public.quizattempts ADD CONSTRAINT quizattempts_userid_fkey FOREIGN KEY (userid) REFERENCES bulsuprofiles(id) ON DELETE CASCADE;

CREATE OR REPLACE FUNCTION public.admin_delete_user(target_user_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
BEGIN
  IF public.get_role() <> 'admin' THEN
    RAISE EXCEPTION 'Only HRMDO Admins can delete user accounts.';
  END IF;
  DELETE FROM auth.users WHERE id = target_user_id;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.auto_issue_certificate()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
AS $function$
DECLARE 
  cert_code TEXT;
BEGIN
  IF NEW.passed = TRUE THEN 
    cert_code := 'BULSU-HRMDO-' || EXTRACT(YEAR FROM NOW()) || '-' || UPPER(SUBSTR(MD5(RANDOM()::TEXT), 1, 6));

    INSERT INTO public.Certificates (certificateCode, userID, contentID, attemptID)
    VALUES (cert_code, NEW.userID, NEW.contentID, NEW.id)
    ON CONFLICT (userID, contentID) DO NOTHING;
  END IF;
  RETURN NEW;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.get_role()
 RETURNS userrole
 LANGUAGE sql
 SECURITY DEFINER
AS $function$
  SELECT role FROM public.BulSUProfiles WHERE id = auth.uid();
$function$
;

CREATE OR REPLACE FUNCTION public.handle_new_user()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
BEGIN 
  INSERT INTO public.bulsuprofiles (
    id, bulsuid, surname, firstname, middleinitial, email, section, role
  )
  VALUES (
    NEW.id,
    COALESCE(NEW.raw_user_meta_data->>'bulsuID', 'TEMP-' || SUBSTR(NEW.id::text, 1, 8)), 
    COALESCE(NEW.raw_user_meta_data->>'surname', 'User'),
    COALESCE(NEW.raw_user_meta_data->>'firstName', 'New'),
    NEW.raw_user_meta_data->>'middleInitial',
    NEW.email,
    NEW.raw_user_meta_data->>'section',
    COALESCE((NEW.raw_user_meta_data->>'role')::public.userrole, 'student'::public.userrole)
  );
  RETURN NEW;
END;
$function$
;

CREATE TRIGGER quiz_passed AFTER INSERT ON public.quizattempts FOR EACH ROW EXECUTE FUNCTION auto_issue_certificate();

ALTER TABLE public.bulsuprofiles ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.certificates ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.content ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.questionnaire ENABLE ROW LEVEL SECURITY;

ALTER TABLE public.quizattempts ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Authenticated users can read the Quiz" ON public.questionnaire AS PERMISSIVE FOR SELECT TO public USING ((auth.role() = 'authenticated'::text));

CREATE POLICY "Authenticated users can view content" ON public.content AS PERMISSIVE FOR SELECT TO public USING (((is_published = true) OR (get_role() = ANY (ARRAY['instructor'::userrole, 'admin'::userrole]))));

CREATE POLICY "Authenticated verification of certificates" ON public.certificates AS PERMISSIVE FOR SELECT TO public USING (true);

CREATE POLICY "Instructors and Admin can manage the Questionnaire" ON public.questionnaire AS PERMISSIVE FOR ALL TO public USING ((get_role() = ANY (ARRAY['instructor'::userrole, 'admin'::userrole])));

CREATE POLICY "Instructors and Admin can modify content" ON public.content AS PERMISSIVE FOR ALL TO public USING ((get_role() = ANY (ARRAY['instructor'::userrole, 'admin'::userrole])));

CREATE POLICY "Only Admin can delete" ON public.bulsuprofiles AS PERMISSIVE FOR DELETE TO public USING ((get_role() = 'admin'::userrole));

CREATE POLICY "Students can submit their own attempts" ON public.quizattempts AS PERMISSIVE FOR INSERT TO public WITH CHECK ((auth.uid() = userid));

CREATE POLICY "System inserts certificate upon passing" ON public.certificates AS PERMISSIVE FOR INSERT TO public WITH CHECK ((auth.uid() = userid));

CREATE POLICY "Users can update own info; Admin can update anyone" ON public.bulsuprofiles AS PERMISSIVE FOR UPDATE TO public USING (((auth.uid() = id) OR (get_role() = 'admin'::userrole)));

CREATE POLICY "Users can view own profile; Instructor view students; Admin vie" ON public.bulsuprofiles AS PERMISSIVE FOR SELECT TO public USING (((auth.uid() = id) OR (get_role() = 'admin'::userrole) OR ((get_role() = 'instructor'::userrole) AND (role = 'student'::userrole))));

CREATE POLICY "Users view own attempts; Instructor/Admin view all" ON public.quizattempts AS PERMISSIVE FOR SELECT TO public USING (((auth.uid() = userid) OR (get_role() = ANY (ARRAY['instructor'::userrole, 'admin'::userrole]))));