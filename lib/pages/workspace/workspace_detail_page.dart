import 'package:flutter/material.dart';
import 'package:gap/gap.dart';
import 'package:studions/models/workspace.dart';
import 'package:studions/pages/workspace/pomodoro_timer_page.dart';
import 'package:studions/theme/app_theme.dart';
import 'package:studions/widgets/workspace_chat_widget.dart';
import 'package:studions/widgets/workspace_files_widget.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Workspace detail page with tabs for chat, files, and pomodoro
class WorkspaceDetailPage extends StatefulWidget {
  final Workspace workspace;

  const WorkspaceDetailPage({super.key, required this.workspace});

  @override
  State<WorkspaceDetailPage> createState() => _WorkspaceDetailPageState();
}

class _WorkspaceDetailPageState extends State<WorkspaceDetailPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final WorkspaceService _workspaceService = WorkspaceService();
  List<WorkspaceMember> _members = [];
  late Workspace _workspace;

  @override
  void initState() {
    super.initState();
    _workspace = widget.workspace;
    _tabController = TabController(length: 3, vsync: this);
    _loadMembers();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadMembers() async {
    try {
      final members = await _workspaceService.getMembers(_workspace.id);
      setState(() {
        _members = members;
      });
    } catch (e) {
      debugPrint('Error loading members: $e');
    }
  }

  bool get _isOwner {
    final currentUserId = Supabase.instance.client.auth.currentUser?.id;
    return _workspace.ownerId == currentUserId;
  }

  bool get _isAdmin {
    final currentUserId = Supabase.instance.client.auth.currentUser?.id;
    final member = _members.firstWhere(
      (m) => m.userId == currentUserId,
      orElse: () => WorkspaceMember(
        id: '',
        workspaceId: '',
        userId: '',
        role: 'member',
        joinedAt: DateTime.now(),
      ),
    );
    return member.isAdmin;
  }

  void _showMembersSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.backgroundCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => _MembersSheet(
        members: _members,
        isAdmin: _isAdmin,
        workspaceId: _workspace.id,
        onRefresh: _loadMembers,
        workspaceService: _workspaceService,
      ),
    );
  }

  void _showInviteDialog() {
    final emailController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Invite Member'),
        content: TextField(
          controller: emailController,
          decoration: const InputDecoration(
            labelText: 'Email Address',
            hintText: 'Enter email to invite',
            prefixIcon: Icon(Icons.email_outlined),
          ),
          keyboardType: TextInputType.emailAddress,
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final email = emailController.text.trim();
              if (email.isEmpty) return;

              try {
                await _workspaceService.sendInvite(
                  workspaceId: _workspace.id,
                  email: email,
                );
                if (context.mounted) {
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Invitation sent to $email')),
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Error sending invite: $e')),
                  );
                }
              }
            },
            child: const Text('Send Invite'),
          ),
        ],
      ),
    );
  }

  void _showSettingsSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.backgroundCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => _SettingsSheet(
        workspace: _workspace,
        isOwner: _isOwner,
        onUpdate: (updated) {
          setState(() => _workspace = updated);
        },
        onLeave: () {
          Navigator.pop(context); // Close sheet
          Navigator.pop(context); // Go back to list
        },
        onDelete: () {
          Navigator.pop(context); // Close sheet
          Navigator.pop(context); // Go back to list
        },
        workspaceService: _workspaceService,
      ),
    );
  }

  void _startPomodoroSession() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => PomodoroTimerPage(
          workspaceId: _workspace.id,
          workspaceName: _workspace.name,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_workspace.name),
        actions: [
          IconButton(
            icon: Stack(
              children: [
                const Icon(Icons.group_outlined),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      color: AppColors.primaryGreen,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    constraints: const BoxConstraints(
                      minWidth: 14,
                      minHeight: 14,
                    ),
                    child: Text(
                      '${_members.length}',
                      style: const TextStyle(
                        fontSize: 10,
                        color: Colors.black,
                        fontWeight: FontWeight.bold,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ],
            ),
            onPressed: _showMembersSheet,
            tooltip: 'Members',
          ),
          if (_isAdmin)
            IconButton(
              icon: const Icon(Icons.person_add_outlined),
              onPressed: _showInviteDialog,
              tooltip: 'Invite Member',
            ),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            onPressed: _showSettingsSheet,
            tooltip: 'Settings',
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(
              icon: Icon(Icons.chat_bubble_outline),
              text: 'Chat',
            ),
            Tab(
              icon: Icon(Icons.folder_outlined),
              text: 'Files',
            ),
            Tab(
              icon: Icon(Icons.timer_outlined),
              text: 'Focus',
            ),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          WorkspaceChatWidget(workspaceId: _workspace.id),
          WorkspaceFilesWidget(workspaceId: _workspace.id),
          _buildPomodoroTab(),
        ],
      ),
    );
  }

  Widget _buildPomodoroTab() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                color: AppColors.primaryGreen.withValues(alpha: 0.2),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.timer,
                size: 64,
                color: AppColors.primaryGreen,
              ),
            ),
            const Gap(32),
            Text(
              'Pomodoro Timer',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const Gap(12),
            Text(
              'Start a distraction-free focus session with your team.',
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: AppColors.textSecondary,
                  ),
              textAlign: TextAlign.center,
            ),
            const Gap(32),
            ElevatedButton.icon(
              onPressed: _startPomodoroSession,
              icon: const Icon(Icons.play_arrow),
              label: const Text('Start Focus Session'),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 32,
                  vertical: 16,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Members bottom sheet
class _MembersSheet extends StatelessWidget {
  final List<WorkspaceMember> members;
  final bool isAdmin;
  final String workspaceId;
  final VoidCallback onRefresh;
  final WorkspaceService workspaceService;

  const _MembersSheet({
    required this.members,
    required this.isAdmin,
    required this.workspaceId,
    required this.onRefresh,
    required this.workspaceService,
  });

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.5,
      minChildSize: 0.3,
      maxChildSize: 0.9,
      expand: false,
      builder: (context, scrollController) {
        return Column(
          children: [
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Text(
                    'Members (${members.length})',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ],
              ),
            ),
            const Gap(16),
            Expanded(
              child: ListView.builder(
                controller: scrollController,
                itemCount: members.length,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemBuilder: (context, index) {
                  final member = members[index];
                  return _buildMemberTile(context, member);
                },
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildMemberTile(BuildContext context, WorkspaceMember member) {
    final currentUserId = Supabase.instance.client.auth.currentUser?.id;
    final isCurrentUser = member.userId == currentUserId;

    return ListTile(
      leading: CircleAvatar(
        backgroundColor: AppColors.primaryGreen.withValues(alpha: 0.2),
        backgroundImage:
            member.userAvatar != null ? NetworkImage(member.userAvatar!) : null,
        child: member.userAvatar == null
            ? Text(
                (member.userName ?? member.userEmail ?? 'U')
                    .substring(0, 1)
                    .toUpperCase(),
                style: const TextStyle(
                  color: AppColors.primaryGreen,
                  fontWeight: FontWeight.bold,
                ),
              )
            : null,
      ),
      title: Text(
        member.userName ?? member.userEmail ?? 'Unknown User',
        style: TextStyle(
          fontWeight: isCurrentUser ? FontWeight.bold : FontWeight.normal,
        ),
      ),
      subtitle: Text(member.role.toUpperCase()),
      trailing: isCurrentUser
          ? const Text(
              'You',
              style: TextStyle(
                color: AppColors.primaryGreen,
                fontWeight: FontWeight.w500,
              ),
            )
          : (isAdmin && !member.isOwner)
              ? IconButton(
                  icon: const Icon(Icons.remove_circle_outline,
                      color: AppColors.error),
                  onPressed: () async {
                    final confirm = await showDialog<bool>(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: const Text('Remove Member'),
                        content: Text(
                            'Remove ${member.userName ?? member.userEmail} from this workspace?'),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context, false),
                            child: const Text('Cancel'),
                          ),
                          ElevatedButton(
                            onPressed: () => Navigator.pop(context, true),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.error,
                            ),
                            child: const Text('Remove'),
                          ),
                        ],
                      ),
                    );
                    if (confirm == true) {
                      try {
                        await workspaceService.removeMember(
                            workspaceId, member.userId);
                        onRefresh();
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                                content: Text('Error removing member: $e')),
                          );
                        }
                      }
                    }
                  },
                )
              : null,
    );
  }
}

/// Settings bottom sheet
class _SettingsSheet extends StatelessWidget {
  final Workspace workspace;
  final bool isOwner;
  final void Function(Workspace) onUpdate;
  final VoidCallback onLeave;
  final VoidCallback onDelete;
  final WorkspaceService workspaceService;

  const _SettingsSheet({
    required this.workspace,
    required this.isOwner,
    required this.onUpdate,
    required this.onLeave,
    required this.onDelete,
    required this.workspaceService,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 4,
            margin: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(
              color: AppColors.border,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Text(
            'Workspace Settings',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const Gap(24),
          if (isOwner) ...[
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Edit Workspace'),
              onTap: () => _showEditDialog(context),
            ),
            const Divider(),
          ],
          if (!isOwner)
            ListTile(
              leading: const Icon(Icons.exit_to_app, color: AppColors.warning),
              title: const Text('Leave Workspace'),
              textColor: AppColors.warning,
              onTap: () => _confirmLeave(context),
            ),
          if (isOwner)
            ListTile(
              leading: const Icon(Icons.delete_outline, color: AppColors.error),
              title: const Text('Delete Workspace'),
              textColor: AppColors.error,
              onTap: () => _confirmDelete(context),
            ),
          const Gap(16),
        ],
      ),
    );
  }

  void _showEditDialog(BuildContext context) {
    final nameController = TextEditingController(text: workspace.name);
    final descController = TextEditingController(text: workspace.description);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Workspace'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              decoration: const InputDecoration(labelText: 'Name'),
            ),
            const Gap(16),
            TextField(
              controller: descController,
              decoration: const InputDecoration(labelText: 'Description'),
              maxLines: 2,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              try {
                final updated = await workspaceService.updateWorkspace(
                  workspaceId: workspace.id,
                  name: nameController.text.trim(),
                  description: descController.text.trim(),
                );
                onUpdate(updated);
                if (ctx.mounted) Navigator.pop(ctx);
              } catch (e) {
                if (ctx.mounted) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    SnackBar(content: Text('Error: $e')),
                  );
                }
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _confirmLeave(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Leave Workspace'),
        content: const Text('Are you sure you want to leave this workspace?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              try {
                await workspaceService.leaveWorkspace(workspace.id);
                if (ctx.mounted) Navigator.pop(ctx);
                onLeave();
              } catch (e) {
                if (ctx.mounted) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    SnackBar(content: Text('Error: $e')),
                  );
                }
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.warning),
            child: const Text('Leave'),
          ),
        ],
      ),
    );
  }

  void _confirmDelete(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Workspace'),
        content: const Text(
          'Are you sure you want to delete this workspace? '
          'This action cannot be undone and all data will be lost.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              try {
                await workspaceService.deleteWorkspace(workspace.id);
                if (ctx.mounted) Navigator.pop(ctx);
                onDelete();
              } catch (e) {
                if (ctx.mounted) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    SnackBar(content: Text('Error: $e')),
                  );
                }
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }
}
