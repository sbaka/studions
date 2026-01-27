-- =============================================================================
-- STUDIONS DATABASE SCHEMA - CLEAN INSTALL
-- =============================================================================

-- Drop all tables (CASCADE will remove policies, triggers, etc.)
DROP TABLE IF EXISTS pomodoro_sessions CASCADE;
DROP TABLE IF EXISTS workspace_files CASCADE;
DROP TABLE IF EXISTS workspace_messages CASCADE;
DROP TABLE IF EXISTS workspace_invites CASCADE;
DROP TABLE IF EXISTS workspace_members CASCADE;
DROP TABLE IF EXISTS workspaces CASCADE;
DROP TABLE IF EXISTS profiles CASCADE;

-- Drop functions
DROP FUNCTION IF EXISTS handle_new_user() CASCADE;

-- =============================================================================
-- CREATE TABLES
-- =============================================================================

-- Profiles Table
CREATE TABLE profiles (
    id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    email TEXT,
    display_name TEXT,
    avatar_url TEXT,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Workspaces Table
CREATE TABLE workspaces (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL,
    description TEXT,
    owner_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    image_url TEXT,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Workspace Members Table
CREATE TABLE workspace_members (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    workspace_id UUID NOT NULL REFERENCES workspaces(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
    role TEXT NOT NULL DEFAULT 'member' CHECK (role IN ('owner', 'admin', 'member')),
    joined_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    UNIQUE(workspace_id, user_id)
);

-- Workspace Invites Table
CREATE TABLE workspace_invites (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    workspace_id UUID NOT NULL REFERENCES workspaces(id) ON DELETE CASCADE,
    invited_email TEXT NOT NULL,
    invited_by_user_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
    status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'accepted', 'declined', 'expired')),
    invite_code TEXT,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    expires_at TIMESTAMP WITH TIME ZONE NOT NULL
);

-- Workspace Messages Table
CREATE TABLE workspace_messages (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    workspace_id UUID NOT NULL REFERENCES workspaces(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
    content TEXT NOT NULL,
    image_url TEXT,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    edited_at TIMESTAMP WITH TIME ZONE,
    is_deleted BOOLEAN DEFAULT FALSE
);

-- Workspace Files Table
CREATE TABLE workspace_files (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    workspace_id UUID NOT NULL REFERENCES workspaces(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
    file_name TEXT NOT NULL,
    file_url TEXT NOT NULL,
    thumbnail_url TEXT,
    file_size INTEGER NOT NULL,
    mime_type TEXT NOT NULL,
    file_type TEXT NOT NULL CHECK (file_type IN ('image', 'document', 'video', 'audio', 'other')),
    description TEXT,
    uploaded_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Pomodoro Sessions Table
CREATE TABLE pomodoro_sessions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    workspace_id UUID NOT NULL REFERENCES workspaces(id) ON DELETE CASCADE,
    started_by_user_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
    focus_duration INTEGER NOT NULL DEFAULT 25,
    short_break_duration INTEGER NOT NULL DEFAULT 5,
    long_break_duration INTEGER NOT NULL DEFAULT 15,
    sessions_before_long_break INTEGER NOT NULL DEFAULT 4,
    completed_sessions INTEGER NOT NULL DEFAULT 0,
    status TEXT NOT NULL DEFAULT 'idle' CHECK (status IN ('idle', 'focusing', 'shortBreak', 'longBreak', 'paused', 'completed')),
    started_at TIMESTAMP WITH TIME ZONE,
    paused_at TIMESTAMP WITH TIME ZONE,
    remaining_seconds INTEGER,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- =============================================================================
-- ENABLE ROW LEVEL SECURITY
-- =============================================================================

ALTER TABLE profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE workspaces ENABLE ROW LEVEL SECURITY;
ALTER TABLE workspace_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE workspace_invites ENABLE ROW LEVEL SECURITY;
ALTER TABLE workspace_messages ENABLE ROW LEVEL SECURITY;
ALTER TABLE workspace_files ENABLE ROW LEVEL SECURITY;
ALTER TABLE pomodoro_sessions ENABLE ROW LEVEL SECURITY;

-- =============================================================================
-- POLICIES
-- =============================================================================

CREATE POLICY "profiles_select" ON profiles FOR SELECT USING (true);
CREATE POLICY "profiles_insert" ON profiles FOR INSERT WITH CHECK (auth.uid() = id);
CREATE POLICY "profiles_update" ON profiles FOR UPDATE USING (auth.uid() = id);

CREATE POLICY "workspaces_select" ON workspaces FOR SELECT USING (true);
CREATE POLICY "workspaces_insert" ON workspaces FOR INSERT WITH CHECK (auth.uid() = owner_id);
CREATE POLICY "workspaces_update" ON workspaces FOR UPDATE USING (auth.uid() = owner_id);
CREATE POLICY "workspaces_delete" ON workspaces FOR DELETE USING (auth.uid() = owner_id);

CREATE POLICY "workspace_members_select" ON workspace_members FOR SELECT USING (true);
CREATE POLICY "workspace_members_insert" ON workspace_members FOR INSERT WITH CHECK (true);
CREATE POLICY "workspace_members_update" ON workspace_members FOR UPDATE USING (true);
CREATE POLICY "workspace_members_delete" ON workspace_members FOR DELETE USING (true);

CREATE POLICY "workspace_invites_select" ON workspace_invites FOR SELECT USING (true);
CREATE POLICY "workspace_invites_insert" ON workspace_invites FOR INSERT WITH CHECK (auth.uid() = invited_by_user_id);
CREATE POLICY "workspace_invites_update" ON workspace_invites FOR UPDATE USING (true);
CREATE POLICY "workspace_invites_delete" ON workspace_invites FOR DELETE USING (true);

CREATE POLICY "workspace_messages_select" ON workspace_messages FOR SELECT USING (true);
CREATE POLICY "workspace_messages_insert" ON workspace_messages FOR INSERT WITH CHECK (auth.uid() = user_id);
CREATE POLICY "workspace_messages_update" ON workspace_messages FOR UPDATE USING (auth.uid() = user_id);
CREATE POLICY "workspace_messages_delete" ON workspace_messages FOR DELETE USING (auth.uid() = user_id);

CREATE POLICY "workspace_files_select" ON workspace_files FOR SELECT USING (true);
CREATE POLICY "workspace_files_insert" ON workspace_files FOR INSERT WITH CHECK (auth.uid() = user_id);
CREATE POLICY "workspace_files_update" ON workspace_files FOR UPDATE USING (auth.uid() = user_id);
CREATE POLICY "workspace_files_delete" ON workspace_files FOR DELETE USING (auth.uid() = user_id);

CREATE POLICY "pomodoro_sessions_select" ON pomodoro_sessions FOR SELECT USING (true);
CREATE POLICY "pomodoro_sessions_insert" ON pomodoro_sessions FOR INSERT WITH CHECK (auth.uid() = started_by_user_id);
CREATE POLICY "pomodoro_sessions_update" ON pomodoro_sessions FOR UPDATE USING (true);
CREATE POLICY "pomodoro_sessions_delete" ON pomodoro_sessions FOR DELETE USING (auth.uid() = started_by_user_id);

-- =============================================================================
-- TRIGGERS
-- =============================================================================

CREATE OR REPLACE FUNCTION handle_new_user()
RETURNS TRIGGER 
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    INSERT INTO public.profiles (id, email, display_name)
    VALUES (NEW.id, NEW.email, COALESCE(NEW.raw_user_meta_data->>'full_name', NEW.email))
    ON CONFLICT (id) DO NOTHING;
    RETURN NEW;
EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'Failed to create profile for user %: %', NEW.id, SQLERRM;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
    AFTER INSERT ON auth.users
    FOR EACH ROW EXECUTE FUNCTION handle_new_user();

-- =============================================================================
-- POPULATE PROFILES FOR EXISTING USERS
-- =============================================================================

INSERT INTO profiles (id, email, display_name)
SELECT id, email, COALESCE(raw_user_meta_data->>'full_name', email)
FROM auth.users
WHERE id NOT IN (SELECT id FROM profiles)
ON CONFLICT (id) DO NOTHING;

-- =============================================================================
-- ENABLE REALTIME
-- =============================================================================

DO $$ 
BEGIN
    ALTER PUBLICATION supabase_realtime ADD TABLE workspace_messages;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$ 
BEGIN
    ALTER PUBLICATION supabase_realtime ADD TABLE pomodoro_sessions;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;