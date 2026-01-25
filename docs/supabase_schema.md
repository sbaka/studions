# Supabase Database Schema

This document describes the database schema required for the Studions workspaces feature.

## Tables

### profiles
User profile information, typically synced with Supabase Auth.

```sql
CREATE TABLE profiles (
    id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    email TEXT,
    display_name TEXT,
    avatar_url TEXT,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Enable Row Level Security
ALTER TABLE profiles ENABLE ROW LEVEL SECURITY;

-- Policy: Users can view all profiles
CREATE POLICY "Public profiles are viewable by everyone" ON profiles
    FOR SELECT USING (true);

-- Policy: Users can update their own profile
CREATE POLICY "Users can update own profile" ON profiles
    FOR UPDATE USING (auth.uid() = id);

-- Trigger to create profile on user signup
CREATE OR REPLACE FUNCTION handle_new_user()
RETURNS TRIGGER AS $$
BEGIN
    INSERT INTO profiles (id, email, display_name)
    VALUES (NEW.id, NEW.email, COALESCE(NEW.raw_user_meta_data->>'full_name', NEW.email));
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

CREATE TRIGGER on_auth_user_created
    AFTER INSERT ON auth.users
    FOR EACH ROW EXECUTE FUNCTION handle_new_user();
```

### workspaces
Main workspace table.

```sql
CREATE TABLE workspaces (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL,
    description TEXT,
    owner_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    image_url TEXT,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Enable Row Level Security
ALTER TABLE workspaces ENABLE ROW LEVEL SECURITY;

-- Policy: Members can view workspace
CREATE POLICY "Workspace members can view workspace" ON workspaces
    FOR SELECT USING (
        EXISTS (
            SELECT 1 FROM workspace_members
            WHERE workspace_members.workspace_id = workspaces.id
            AND workspace_members.user_id = auth.uid()
        )
    );

-- Policy: Owner can update workspace
CREATE POLICY "Owner can update workspace" ON workspaces
    FOR UPDATE USING (owner_id = auth.uid());

-- Policy: Owner can delete workspace
CREATE POLICY "Owner can delete workspace" ON workspaces
    FOR DELETE USING (owner_id = auth.uid());

-- Policy: Authenticated users can create workspace
CREATE POLICY "Authenticated users can create workspace" ON workspaces
    FOR INSERT WITH CHECK (auth.uid() = owner_id);
```

### workspace_members
Workspace membership tracking.

```sql
CREATE TABLE workspace_members (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    workspace_id UUID NOT NULL REFERENCES workspaces(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    role TEXT NOT NULL DEFAULT 'member' CHECK (role IN ('owner', 'admin', 'member')),
    joined_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    UNIQUE(workspace_id, user_id)
);

-- Enable Row Level Security
ALTER TABLE workspace_members ENABLE ROW LEVEL SECURITY;

-- Policy: Members can view other members
CREATE POLICY "Members can view workspace members" ON workspace_members
    FOR SELECT USING (
        EXISTS (
            SELECT 1 FROM workspace_members wm
            WHERE wm.workspace_id = workspace_members.workspace_id
            AND wm.user_id = auth.uid()
        )
    );

-- Policy: Admins can add members
CREATE POLICY "Admins can add members" ON workspace_members
    FOR INSERT WITH CHECK (
        EXISTS (
            SELECT 1 FROM workspace_members
            WHERE workspace_id = workspace_members.workspace_id
            AND user_id = auth.uid()
            AND role IN ('owner', 'admin')
        )
        OR
        -- Allow users to add themselves via invite
        user_id = auth.uid()
    );

-- Policy: Admins can remove members
CREATE POLICY "Admins can remove members" ON workspace_members
    FOR DELETE USING (
        -- Admins can remove non-owners
        (
            EXISTS (
                SELECT 1 FROM workspace_members wm
                WHERE wm.workspace_id = workspace_members.workspace_id
                AND wm.user_id = auth.uid()
                AND wm.role IN ('owner', 'admin')
            )
            AND workspace_members.role != 'owner'
        )
        OR
        -- Users can remove themselves
        user_id = auth.uid()
    );
```

### workspace_invites
Workspace invitations.

```sql
CREATE TABLE workspace_invites (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    workspace_id UUID NOT NULL REFERENCES workspaces(id) ON DELETE CASCADE,
    invited_email TEXT NOT NULL,
    invited_by_user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'accepted', 'declined', 'expired')),
    invite_code TEXT,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    expires_at TIMESTAMP WITH TIME ZONE NOT NULL
);

-- Enable Row Level Security
ALTER TABLE workspace_invites ENABLE ROW LEVEL SECURITY;

-- Policy: Admins can view invites for their workspace
CREATE POLICY "Admins can view workspace invites" ON workspace_invites
    FOR SELECT USING (
        EXISTS (
            SELECT 1 FROM workspace_members
            WHERE workspace_id = workspace_invites.workspace_id
            AND user_id = auth.uid()
            AND role IN ('owner', 'admin')
        )
        OR
        -- Invited users can see their own invites
        invited_email = (SELECT email FROM auth.users WHERE id = auth.uid())
    );

-- Policy: Admins can create invites
CREATE POLICY "Admins can create invites" ON workspace_invites
    FOR INSERT WITH CHECK (
        EXISTS (
            SELECT 1 FROM workspace_members
            WHERE workspace_id = workspace_invites.workspace_id
            AND user_id = auth.uid()
            AND role IN ('owner', 'admin')
        )
    );

-- Policy: Admins can update/delete invites
CREATE POLICY "Admins can manage invites" ON workspace_invites
    FOR UPDATE USING (
        EXISTS (
            SELECT 1 FROM workspace_members
            WHERE workspace_id = workspace_invites.workspace_id
            AND user_id = auth.uid()
            AND role IN ('owner', 'admin')
        )
        OR
        -- Invited users can accept/decline
        invited_email = (SELECT email FROM auth.users WHERE id = auth.uid())
    );

CREATE POLICY "Admins can delete invites" ON workspace_invites
    FOR DELETE USING (
        EXISTS (
            SELECT 1 FROM workspace_members
            WHERE workspace_id = workspace_invites.workspace_id
            AND user_id = auth.uid()
            AND role IN ('owner', 'admin')
        )
    );
```

### workspace_messages
Chat messages within workspaces.

```sql
CREATE TABLE workspace_messages (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    workspace_id UUID NOT NULL REFERENCES workspaces(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    content TEXT NOT NULL,
    image_url TEXT,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    edited_at TIMESTAMP WITH TIME ZONE,
    is_deleted BOOLEAN DEFAULT FALSE
);

-- Enable Row Level Security
ALTER TABLE workspace_messages ENABLE ROW LEVEL SECURITY;

-- Policy: Members can view messages
CREATE POLICY "Members can view workspace messages" ON workspace_messages
    FOR SELECT USING (
        EXISTS (
            SELECT 1 FROM workspace_members
            WHERE workspace_id = workspace_messages.workspace_id
            AND user_id = auth.uid()
        )
    );

-- Policy: Members can send messages
CREATE POLICY "Members can send messages" ON workspace_messages
    FOR INSERT WITH CHECK (
        user_id = auth.uid()
        AND EXISTS (
            SELECT 1 FROM workspace_members
            WHERE workspace_id = workspace_messages.workspace_id
            AND user_id = auth.uid()
        )
    );

-- Policy: Users can update their own messages
CREATE POLICY "Users can update own messages" ON workspace_messages
    FOR UPDATE USING (user_id = auth.uid());

-- Enable Realtime for messages
ALTER PUBLICATION supabase_realtime ADD TABLE workspace_messages;
```

### workspace_files
Files shared within workspaces.

```sql
CREATE TABLE workspace_files (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    workspace_id UUID NOT NULL REFERENCES workspaces(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    file_name TEXT NOT NULL,
    file_url TEXT NOT NULL,
    thumbnail_url TEXT,
    file_size INTEGER NOT NULL,
    mime_type TEXT NOT NULL,
    file_type TEXT NOT NULL CHECK (file_type IN ('image', 'document', 'video', 'audio', 'other')),
    description TEXT,
    uploaded_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Enable Row Level Security
ALTER TABLE workspace_files ENABLE ROW LEVEL SECURITY;

-- Policy: Members can view files
CREATE POLICY "Members can view workspace files" ON workspace_files
    FOR SELECT USING (
        EXISTS (
            SELECT 1 FROM workspace_members
            WHERE workspace_id = workspace_files.workspace_id
            AND user_id = auth.uid()
        )
    );

-- Policy: Members can upload files
CREATE POLICY "Members can upload files" ON workspace_files
    FOR INSERT WITH CHECK (
        user_id = auth.uid()
        AND EXISTS (
            SELECT 1 FROM workspace_members
            WHERE workspace_id = workspace_files.workspace_id
            AND user_id = auth.uid()
        )
    );

-- Policy: Users can delete their own files or admins can delete any
CREATE POLICY "Users can delete files" ON workspace_files
    FOR DELETE USING (
        user_id = auth.uid()
        OR EXISTS (
            SELECT 1 FROM workspace_members
            WHERE workspace_id = workspace_files.workspace_id
            AND user_id = auth.uid()
            AND role IN ('owner', 'admin')
        )
    );
```

### pomodoro_sessions
Pomodoro timer sessions for workspaces.

```sql
CREATE TABLE pomodoro_sessions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    workspace_id UUID NOT NULL REFERENCES workspaces(id) ON DELETE CASCADE,
    started_by_user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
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

-- Enable Row Level Security
ALTER TABLE pomodoro_sessions ENABLE ROW LEVEL SECURITY;

-- Policy: Members can view sessions
CREATE POLICY "Members can view pomodoro sessions" ON pomodoro_sessions
    FOR SELECT USING (
        EXISTS (
            SELECT 1 FROM workspace_members
            WHERE workspace_id = pomodoro_sessions.workspace_id
            AND user_id = auth.uid()
        )
    );

-- Policy: Members can create sessions
CREATE POLICY "Members can create pomodoro sessions" ON pomodoro_sessions
    FOR INSERT WITH CHECK (
        started_by_user_id = auth.uid()
        AND EXISTS (
            SELECT 1 FROM workspace_members
            WHERE workspace_id = pomodoro_sessions.workspace_id
            AND user_id = auth.uid()
        )
    );

-- Policy: Members can update sessions
CREATE POLICY "Members can update pomodoro sessions" ON pomodoro_sessions
    FOR UPDATE USING (
        EXISTS (
            SELECT 1 FROM workspace_members
            WHERE workspace_id = pomodoro_sessions.workspace_id
            AND user_id = auth.uid()
        )
    );

-- Policy: Creator can delete sessions
CREATE POLICY "Creator can delete pomodoro sessions" ON pomodoro_sessions
    FOR DELETE USING (started_by_user_id = auth.uid());

-- Enable Realtime for pomodoro sessions
ALTER PUBLICATION supabase_realtime ADD TABLE pomodoro_sessions;
```

## Storage Buckets

### workspace-files
Create a storage bucket for workspace files:

```sql
-- Create the bucket (do this in Supabase Dashboard or via API)
INSERT INTO storage.buckets (id, name, public)
VALUES ('workspace-files', 'workspace-files', true);

-- Policy: Members can upload files
CREATE POLICY "Members can upload workspace files"
ON storage.objects FOR INSERT
WITH CHECK (
    bucket_id = 'workspace-files'
    AND EXISTS (
        SELECT 1 FROM workspace_members
        WHERE workspace_id = (storage.foldername(name))[1]::uuid
        AND user_id = auth.uid()
    )
);

-- Policy: Anyone can view public files
CREATE POLICY "Public files are viewable"
ON storage.objects FOR SELECT
USING (bucket_id = 'workspace-files');

-- Policy: Uploaders can delete their files
CREATE POLICY "Uploaders can delete files"
ON storage.objects FOR DELETE
USING (
    bucket_id = 'workspace-files'
    AND auth.uid()::text = (storage.foldername(name))[2]
);
```

## Setup Instructions

1. Go to your Supabase Dashboard
2. Navigate to SQL Editor
3. Run each table creation script in order (profiles first, then workspaces, etc.)
4. Go to Storage and create the `workspace-files` bucket
5. Apply the storage policies
6. Enable Realtime for the required tables in Database > Replication
