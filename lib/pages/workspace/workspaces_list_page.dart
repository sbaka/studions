import 'package:flutter/material.dart';
import 'package:gap/gap.dart';
import 'package:studions/models/workspace.dart';
import 'package:studions/pages/workspace/workspace_detail_page.dart';
import 'package:studions/theme/app_theme.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Page displaying all workspaces the user belongs to
class WorkspacesListPage extends StatefulWidget {
  const WorkspacesListPage({super.key});

  @override
  State<WorkspacesListPage> createState() => _WorkspacesListPageState();
}

class _WorkspacesListPageState extends State<WorkspacesListPage> {
  final WorkspaceService _workspaceService = WorkspaceService();
  List<Workspace> _workspaces = [];
  List<WorkspaceInvite> _pendingInvites = [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final workspaces = await _workspaceService.getWorkspaces();
      final invites = await _workspaceService.getMyInvites();

      setState(() {
        _workspaces = workspaces;
        _pendingInvites = invites;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _createWorkspace() async {
    final nameController = TextEditingController();
    final descriptionController = TextEditingController();

    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Create Workspace'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              decoration: const InputDecoration(
                labelText: 'Workspace Name',
                hintText: 'Enter workspace name',
              ),
              autofocus: true,
            ),
            const Gap(16),
            TextField(
              controller: descriptionController,
              decoration: const InputDecoration(
                labelText: 'Description (optional)',
                hintText: 'Enter description',
              ),
              maxLines: 2,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Create'),
          ),
        ],
      ),
    );

    if (result == true && nameController.text.trim().isNotEmpty) {
      try {
        await _workspaceService.createWorkspace(
          name: nameController.text.trim(),
          description: descriptionController.text.trim().isEmpty
              ? null
              : descriptionController.text.trim(),
        );
        await _loadData();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Workspace created successfully')),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error creating workspace: $e')),
          );
        }
      }
    }
  }

  Future<void> _acceptInvite(WorkspaceInvite invite) async {
    try {
      await _workspaceService.acceptInvite(invite.id);
      await _loadData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Invite accepted! You are now a member.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error accepting invite: $e')),
        );
      }
    }
  }

  Future<void> _declineInvite(WorkspaceInvite invite) async {
    try {
      await _workspaceService.declineInvite(invite.id);
      await _loadData();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error declining invite: $e')),
        );
      }
    }
  }

  void _openWorkspace(Workspace workspace) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => WorkspaceDetailPage(workspace: workspace),
      ),
    ).then((_) => _loadData());
  }

  Future<void> _signOut() async {
    await Supabase.instance.client.auth.signOut();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Workspaces'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadData,
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: _signOut,
            tooltip: 'Sign Out',
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? _buildErrorWidget()
              : _buildContent(),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _createWorkspace,
        icon: const Icon(Icons.add),
        label: const Text('New Workspace'),
      ),
    );
  }

  Widget _buildErrorWidget() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.error_outline,
            size: 64,
            color: AppColors.error,
          ),
          const Gap(16),
          Text(
            'Error loading workspaces',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const Gap(8),
          Text(
            _error!,
            style: Theme.of(context).textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
          const Gap(24),
          ElevatedButton(
            onPressed: _loadData,
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }

  Widget _buildContent() {
    if (_workspaces.isEmpty && _pendingInvites.isEmpty) {
      return _buildEmptyState();
    }

    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_pendingInvites.isNotEmpty) ...[
            Text(
              'Pending Invites',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const Gap(12),
            ..._pendingInvites.map(_buildInviteCard),
            const Gap(24),
          ],
          if (_workspaces.isNotEmpty) ...[
            Text(
              'Your Workspaces',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const Gap(12),
            ..._workspaces.map(_buildWorkspaceCard),
          ],
          const Gap(80), // Space for FAB
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.workspaces_outlined,
              size: 96,
              color: AppColors.textMuted,
            ),
            const Gap(24),
            Text(
              'No Workspaces Yet',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const Gap(12),
            Text(
              'Create your first workspace to start collaborating with others.',
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: AppColors.textSecondary,
                  ),
              textAlign: TextAlign.center,
            ),
            const Gap(32),
            ElevatedButton.icon(
              onPressed: _createWorkspace,
              icon: const Icon(Icons.add),
              label: const Text('Create Workspace'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInviteCard(WorkspaceInvite invite) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: AppColors.primaryGreen.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.mail_outline,
                color: AppColors.primaryGreen,
              ),
            ),
            const Gap(16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Workspace Invitation',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  Text(
                    'You have been invited to join a workspace',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const Gap(12),
            IconButton(
              icon: const Icon(Icons.close, color: AppColors.error),
              onPressed: () => _declineInvite(invite),
              tooltip: 'Decline',
            ),
            IconButton(
              icon: const Icon(Icons.check, color: AppColors.success),
              onPressed: () => _acceptInvite(invite),
              tooltip: 'Accept',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWorkspaceCard(Workspace workspace) {
    final isOwner =
        workspace.ownerId == Supabase.instance.client.auth.currentUser?.id;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: () => _openWorkspace(workspace),
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: AppColors.primaryGreen.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Center(
                  child: Text(
                    workspace.name.substring(0, 1).toUpperCase(),
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primaryGreen,
                    ),
                  ),
                ),
              ),
              const Gap(16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            workspace.name,
                            style: Theme.of(context).textTheme.labelLarge,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (isOwner)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color:
                                  AppColors.primaryGreen.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text(
                              'Owner',
                              style: TextStyle(
                                fontSize: 10,
                                color: AppColors.primaryGreen,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (workspace.description != null &&
                        workspace.description!.isNotEmpty) ...[
                      const Gap(4),
                      Text(
                        workspace.description!,
                        style: Theme.of(context).textTheme.bodySmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
              const Gap(8),
              const Icon(
                Icons.chevron_right,
                color: AppColors.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
