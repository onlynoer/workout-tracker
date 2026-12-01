--
-- PostgreSQL database dump
--

\restrict IyimbeaccHjxh7fCJHL5vd6L8sIikDe5xTUl3RWzvql21RgRKuIwJ11Mr1cjN66

-- Dumped from database version 16.16 (Debian 16.16-1.pgdg13+1)
-- Dumped by pg_dump version 16.16 (Debian 16.16-1.pgdg13+1)

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: data_sources; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.data_sources (
    source_id integer NOT NULL,
    source_name character varying(100) NOT NULL,
    source_url character varying(255) NOT NULL,
    maintainer character varying(100) NOT NULL,
    license character varying(150) NOT NULL,
    retrieved_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: data_sources_source_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.data_sources_source_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: data_sources_source_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.data_sources_source_id_seq OWNED BY public.data_sources.source_id;


--
-- Name: equipment; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.equipment (
    equipment_id integer NOT NULL,
    equipment_name character varying(50) NOT NULL
);


--
-- Name: equipment_equipment_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.equipment_equipment_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: equipment_equipment_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.equipment_equipment_id_seq OWNED BY public.equipment.equipment_id;


--
-- Name: exercise_equipment; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.exercise_equipment (
    exercise_id integer NOT NULL,
    equipment_id integer NOT NULL
);


--
-- Name: exercise_muscles; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.exercise_muscles (
    exercise_id integer NOT NULL,
    muscle_id integer NOT NULL,
    is_primary boolean NOT NULL
);


--
-- Name: exercise_sets; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.exercise_sets (
    set_id integer NOT NULL,
    session_exercise_id integer NOT NULL,
    set_number smallint NOT NULL,
    repetitions smallint NOT NULL,
    weight_lbs numeric(6,2) DEFAULT 0 NOT NULL,
    CONSTRAINT ck_exercise_sets_number CHECK ((set_number > 0)),
    CONSTRAINT ck_exercise_sets_reps CHECK (((repetitions >= 0) AND (repetitions <= 200))),
    CONSTRAINT ck_exercise_sets_weight CHECK ((weight_lbs >= (0)::numeric))
);


--
-- Name: exercise_sets_set_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.exercise_sets_set_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: exercise_sets_set_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.exercise_sets_set_id_seq OWNED BY public.exercise_sets.set_id;


--
-- Name: exercises; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.exercises (
    exercise_id integer NOT NULL,
    muscle_group_id integer NOT NULL,
    exercise_name character varying(150) NOT NULL,
    description text,
    source_id integer,
    external_id character varying(64),
    source_author character varying(255),
    license character varying(30),
    CONSTRAINT ck_exercises_source_pair CHECK (((source_id IS NULL) = (external_id IS NULL)))
);


--
-- Name: exercises_exercise_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.exercises_exercise_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: exercises_exercise_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.exercises_exercise_id_seq OWNED BY public.exercises.exercise_id;


--
-- Name: muscle_groups; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.muscle_groups (
    muscle_group_id integer NOT NULL,
    group_name character varying(50) NOT NULL,
    body_region character varying(20) NOT NULL,
    description character varying(255),
    CONSTRAINT ck_muscle_groups_region CHECK (((body_region)::text = ANY ((ARRAY['upper'::character varying, 'lower'::character varying, 'core'::character varying, 'full body'::character varying])::text[])))
);


--
-- Name: muscle_groups_muscle_group_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.muscle_groups_muscle_group_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: muscle_groups_muscle_group_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.muscle_groups_muscle_group_id_seq OWNED BY public.muscle_groups.muscle_group_id;


--
-- Name: muscles; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.muscles (
    muscle_id integer NOT NULL,
    muscle_name character varying(80) NOT NULL,
    common_name character varying(50),
    is_front boolean NOT NULL
);


--
-- Name: muscles_muscle_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.muscles_muscle_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: muscles_muscle_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.muscles_muscle_id_seq OWNED BY public.muscles.muscle_id;


--
-- Name: plan_exercises; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.plan_exercises (
    plan_exercise_id integer NOT NULL,
    plan_workout_id integer NOT NULL,
    exercise_id integer NOT NULL,
    exercise_order smallint NOT NULL,
    target_sets smallint NOT NULL,
    target_reps smallint NOT NULL,
    target_weight_lbs numeric(6,2),
    CONSTRAINT ck_plan_exercises_order CHECK ((exercise_order > 0)),
    CONSTRAINT ck_plan_exercises_reps CHECK (((target_reps >= 1) AND (target_reps <= 100))),
    CONSTRAINT ck_plan_exercises_sets CHECK (((target_sets >= 1) AND (target_sets <= 20))),
    CONSTRAINT ck_plan_exercises_weight CHECK ((target_weight_lbs >= (0)::numeric))
);


--
-- Name: plan_exercises_plan_exercise_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.plan_exercises_plan_exercise_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: plan_exercises_plan_exercise_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.plan_exercises_plan_exercise_id_seq OWNED BY public.plan_exercises.plan_exercise_id;


--
-- Name: plan_workouts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.plan_workouts (
    plan_workout_id integer NOT NULL,
    plan_id integer NOT NULL,
    workout_name character varying(100) NOT NULL,
    workout_order smallint NOT NULL,
    CONSTRAINT ck_plan_workouts_order CHECK ((workout_order > 0))
);


--
-- Name: plan_workouts_plan_workout_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.plan_workouts_plan_workout_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: plan_workouts_plan_workout_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.plan_workouts_plan_workout_id_seq OWNED BY public.plan_workouts.plan_workout_id;


--
-- Name: session_exercises; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.session_exercises (
    session_exercise_id integer NOT NULL,
    session_id integer NOT NULL,
    plan_exercise_id integer NOT NULL,
    notes character varying(500)
);


--
-- Name: session_exercises_session_exercise_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.session_exercises_session_exercise_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: session_exercises_session_exercise_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.session_exercises_session_exercise_id_seq OWNED BY public.session_exercises.session_exercise_id;


--
-- Name: users; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.users (
    user_id uuid DEFAULT gen_random_uuid() NOT NULL,
    username character varying(50) NOT NULL,
    email character varying(255) NOT NULL,
    password_hash character varying(255) NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT ck_users_email CHECK (((email)::text ~~ '%_@_%.__%'::text))
);


--
-- Name: workout_plans; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.workout_plans (
    plan_id integer NOT NULL,
    user_id uuid NOT NULL,
    plan_name character varying(100) NOT NULL,
    description character varying(500),
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    is_active boolean DEFAULT true NOT NULL
);


--
-- Name: workout_plans_plan_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.workout_plans_plan_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: workout_plans_plan_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.workout_plans_plan_id_seq OWNED BY public.workout_plans.plan_id;


--
-- Name: workout_sessions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.workout_sessions (
    session_id integer NOT NULL,
    plan_workout_id integer NOT NULL,
    session_date timestamp with time zone DEFAULT now() NOT NULL,
    duration_mins smallint,
    session_notes character varying(500),
    CONSTRAINT ck_workout_sessions_duration CHECK (((duration_mins >= 1) AND (duration_mins <= 600)))
);


--
-- Name: workout_sessions_session_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.workout_sessions_session_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: workout_sessions_session_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.workout_sessions_session_id_seq OWNED BY public.workout_sessions.session_id;


--
-- Name: data_sources source_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.data_sources ALTER COLUMN source_id SET DEFAULT nextval('public.data_sources_source_id_seq'::regclass);


--
-- Name: equipment equipment_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.equipment ALTER COLUMN equipment_id SET DEFAULT nextval('public.equipment_equipment_id_seq'::regclass);


--
-- Name: exercise_sets set_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.exercise_sets ALTER COLUMN set_id SET DEFAULT nextval('public.exercise_sets_set_id_seq'::regclass);


--
-- Name: exercises exercise_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.exercises ALTER COLUMN exercise_id SET DEFAULT nextval('public.exercises_exercise_id_seq'::regclass);


--
-- Name: muscle_groups muscle_group_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.muscle_groups ALTER COLUMN muscle_group_id SET DEFAULT nextval('public.muscle_groups_muscle_group_id_seq'::regclass);


--
-- Name: muscles muscle_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.muscles ALTER COLUMN muscle_id SET DEFAULT nextval('public.muscles_muscle_id_seq'::regclass);


--
-- Name: plan_exercises plan_exercise_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.plan_exercises ALTER COLUMN plan_exercise_id SET DEFAULT nextval('public.plan_exercises_plan_exercise_id_seq'::regclass);


--
-- Name: plan_workouts plan_workout_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.plan_workouts ALTER COLUMN plan_workout_id SET DEFAULT nextval('public.plan_workouts_plan_workout_id_seq'::regclass);


--
-- Name: session_exercises session_exercise_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.session_exercises ALTER COLUMN session_exercise_id SET DEFAULT nextval('public.session_exercises_session_exercise_id_seq'::regclass);


--
-- Name: workout_plans plan_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.workout_plans ALTER COLUMN plan_id SET DEFAULT nextval('public.workout_plans_plan_id_seq'::regclass);


--
-- Name: workout_sessions session_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.workout_sessions ALTER COLUMN session_id SET DEFAULT nextval('public.workout_sessions_session_id_seq'::regclass);


--
-- Name: data_sources data_sources_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.data_sources
    ADD CONSTRAINT data_sources_pkey PRIMARY KEY (source_id);


--
-- Name: equipment equipment_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.equipment
    ADD CONSTRAINT equipment_pkey PRIMARY KEY (equipment_id);


--
-- Name: exercise_equipment exercise_equipment_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.exercise_equipment
    ADD CONSTRAINT exercise_equipment_pkey PRIMARY KEY (exercise_id, equipment_id);


--
-- Name: exercise_muscles exercise_muscles_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.exercise_muscles
    ADD CONSTRAINT exercise_muscles_pkey PRIMARY KEY (exercise_id, muscle_id);


--
-- Name: exercise_sets exercise_sets_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.exercise_sets
    ADD CONSTRAINT exercise_sets_pkey PRIMARY KEY (set_id);


--
-- Name: exercises exercises_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.exercises
    ADD CONSTRAINT exercises_pkey PRIMARY KEY (exercise_id);


--
-- Name: muscle_groups muscle_groups_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.muscle_groups
    ADD CONSTRAINT muscle_groups_pkey PRIMARY KEY (muscle_group_id);


--
-- Name: muscles muscles_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.muscles
    ADD CONSTRAINT muscles_pkey PRIMARY KEY (muscle_id);


--
-- Name: plan_exercises plan_exercises_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.plan_exercises
    ADD CONSTRAINT plan_exercises_pkey PRIMARY KEY (plan_exercise_id);


--
-- Name: plan_workouts plan_workouts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.plan_workouts
    ADD CONSTRAINT plan_workouts_pkey PRIMARY KEY (plan_workout_id);


--
-- Name: session_exercises session_exercises_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.session_exercises
    ADD CONSTRAINT session_exercises_pkey PRIMARY KEY (session_exercise_id);


--
-- Name: data_sources uq_data_sources_name; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.data_sources
    ADD CONSTRAINT uq_data_sources_name UNIQUE (source_name);


--
-- Name: equipment uq_equipment_name; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.equipment
    ADD CONSTRAINT uq_equipment_name UNIQUE (equipment_name);


--
-- Name: exercise_sets uq_exercise_sets_number; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.exercise_sets
    ADD CONSTRAINT uq_exercise_sets_number UNIQUE (session_exercise_id, set_number);


--
-- Name: exercises uq_exercises_source_external; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.exercises
    ADD CONSTRAINT uq_exercises_source_external UNIQUE (source_id, external_id);


--
-- Name: muscle_groups uq_muscle_groups_name; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.muscle_groups
    ADD CONSTRAINT uq_muscle_groups_name UNIQUE (group_name);


--
-- Name: muscles uq_muscles_name; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.muscles
    ADD CONSTRAINT uq_muscles_name UNIQUE (muscle_name);


--
-- Name: plan_exercises uq_plan_exercises_exercise; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.plan_exercises
    ADD CONSTRAINT uq_plan_exercises_exercise UNIQUE (plan_workout_id, exercise_id);


--
-- Name: plan_exercises uq_plan_exercises_order; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.plan_exercises
    ADD CONSTRAINT uq_plan_exercises_order UNIQUE (plan_workout_id, exercise_order);


--
-- Name: plan_workouts uq_plan_workouts_name; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.plan_workouts
    ADD CONSTRAINT uq_plan_workouts_name UNIQUE (plan_id, workout_name);


--
-- Name: plan_workouts uq_plan_workouts_order; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.plan_workouts
    ADD CONSTRAINT uq_plan_workouts_order UNIQUE (plan_id, workout_order);


--
-- Name: session_exercises uq_session_exercises; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.session_exercises
    ADD CONSTRAINT uq_session_exercises UNIQUE (session_id, plan_exercise_id);


--
-- Name: users uq_users_email; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT uq_users_email UNIQUE (email);


--
-- Name: users uq_users_username; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT uq_users_username UNIQUE (username);


--
-- Name: workout_plans uq_workout_plans_user_name; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.workout_plans
    ADD CONSTRAINT uq_workout_plans_user_name UNIQUE (user_id, plan_name);


--
-- Name: workout_sessions uq_workout_sessions_workout_date; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.workout_sessions
    ADD CONSTRAINT uq_workout_sessions_workout_date UNIQUE (plan_workout_id, session_date);


--
-- Name: users users_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_pkey PRIMARY KEY (user_id);


--
-- Name: workout_plans workout_plans_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.workout_plans
    ADD CONSTRAINT workout_plans_pkey PRIMARY KEY (plan_id);


--
-- Name: workout_sessions workout_sessions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.workout_sessions
    ADD CONSTRAINT workout_sessions_pkey PRIMARY KEY (session_id);


--
-- Name: ix_exercise_equipment_equipment; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_exercise_equipment_equipment ON public.exercise_equipment USING btree (equipment_id);


--
-- Name: ix_exercise_muscles_muscle; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_exercise_muscles_muscle ON public.exercise_muscles USING btree (muscle_id);


--
-- Name: ix_exercises_muscle_group; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_exercises_muscle_group ON public.exercises USING btree (muscle_group_id);


--
-- Name: ix_plan_exercises_exercise; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_plan_exercises_exercise ON public.plan_exercises USING btree (exercise_id);


--
-- Name: ix_session_exercises_plan_exercise; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_session_exercises_plan_exercise ON public.session_exercises USING btree (plan_exercise_id);


--
-- Name: ix_workout_sessions_date; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ix_workout_sessions_date ON public.workout_sessions USING btree (session_date);


--
-- Name: uq_exercises_name_ci; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_exercises_name_ci ON public.exercises USING btree (lower((exercise_name)::text));


--
-- Name: exercise_equipment exercise_equipment_equipment_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.exercise_equipment
    ADD CONSTRAINT exercise_equipment_equipment_id_fkey FOREIGN KEY (equipment_id) REFERENCES public.equipment(equipment_id) ON DELETE RESTRICT;


--
-- Name: exercise_equipment exercise_equipment_exercise_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.exercise_equipment
    ADD CONSTRAINT exercise_equipment_exercise_id_fkey FOREIGN KEY (exercise_id) REFERENCES public.exercises(exercise_id) ON DELETE CASCADE;


--
-- Name: exercise_muscles exercise_muscles_exercise_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.exercise_muscles
    ADD CONSTRAINT exercise_muscles_exercise_id_fkey FOREIGN KEY (exercise_id) REFERENCES public.exercises(exercise_id) ON DELETE CASCADE;


--
-- Name: exercise_muscles exercise_muscles_muscle_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.exercise_muscles
    ADD CONSTRAINT exercise_muscles_muscle_id_fkey FOREIGN KEY (muscle_id) REFERENCES public.muscles(muscle_id) ON DELETE RESTRICT;


--
-- Name: exercise_sets exercise_sets_session_exercise_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.exercise_sets
    ADD CONSTRAINT exercise_sets_session_exercise_id_fkey FOREIGN KEY (session_exercise_id) REFERENCES public.session_exercises(session_exercise_id) ON DELETE CASCADE;


--
-- Name: exercises exercises_muscle_group_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.exercises
    ADD CONSTRAINT exercises_muscle_group_id_fkey FOREIGN KEY (muscle_group_id) REFERENCES public.muscle_groups(muscle_group_id) ON DELETE RESTRICT;


--
-- Name: exercises exercises_source_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.exercises
    ADD CONSTRAINT exercises_source_id_fkey FOREIGN KEY (source_id) REFERENCES public.data_sources(source_id) ON DELETE RESTRICT;


--
-- Name: plan_exercises plan_exercises_exercise_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.plan_exercises
    ADD CONSTRAINT plan_exercises_exercise_id_fkey FOREIGN KEY (exercise_id) REFERENCES public.exercises(exercise_id) ON DELETE RESTRICT;


--
-- Name: plan_exercises plan_exercises_plan_workout_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.plan_exercises
    ADD CONSTRAINT plan_exercises_plan_workout_id_fkey FOREIGN KEY (plan_workout_id) REFERENCES public.plan_workouts(plan_workout_id) ON DELETE CASCADE;


--
-- Name: plan_workouts plan_workouts_plan_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.plan_workouts
    ADD CONSTRAINT plan_workouts_plan_id_fkey FOREIGN KEY (plan_id) REFERENCES public.workout_plans(plan_id) ON DELETE CASCADE;


--
-- Name: session_exercises session_exercises_plan_exercise_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.session_exercises
    ADD CONSTRAINT session_exercises_plan_exercise_id_fkey FOREIGN KEY (plan_exercise_id) REFERENCES public.plan_exercises(plan_exercise_id) ON DELETE RESTRICT;


--
-- Name: session_exercises session_exercises_session_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.session_exercises
    ADD CONSTRAINT session_exercises_session_id_fkey FOREIGN KEY (session_id) REFERENCES public.workout_sessions(session_id) ON DELETE CASCADE;


--
-- Name: workout_plans workout_plans_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.workout_plans
    ADD CONSTRAINT workout_plans_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(user_id) ON DELETE CASCADE;


--
-- Name: workout_sessions workout_sessions_plan_workout_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.workout_sessions
    ADD CONSTRAINT workout_sessions_plan_workout_id_fkey FOREIGN KEY (plan_workout_id) REFERENCES public.plan_workouts(plan_workout_id) ON DELETE RESTRICT;


--
-- PostgreSQL database dump complete
--

\unrestrict IyimbeaccHjxh7fCJHL5vd6L8sIikDe5xTUl3RWzvql21RgRKuIwJ11Mr1cjN66

