// lib/screens/project_list_screen.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../models/project.dart';
import '../services/api_client.dart';
import '../services/providers.dart';
import 'project_console_screen.dart';

class ProjectListScreen extends ConsumerStatefulWidget {
  const ProjectListScreen({super.key});

  @override
  ConsumerState<ProjectListScreen> createState() => _ProjectListScreenState();
}

class _ProjectListScreenState extends ConsumerState<ProjectListScreen> {
  String _baseUrl = 'http://localhost:8000';
  late ApiClient _apiClient;
  List<ProjectSummary>? _projects;
  String? _errorMessage;
  bool _isLoading = false;
  bool _isNavigating = false;

  @override
  void initState() {
    super.initState();
    _apiClient = ApiClient(baseUrl: _baseUrl);
    _refreshProjects();
  }

  void _updateBaseUrl(String newUrl) {
    if (newUrl.isEmpty) return;
    // Normalize URL
    String normalized = newUrl.trim();
    if (!normalized.startsWith('http://') && !normalized.startsWith('https://')) {
      normalized = 'http://$normalized';
    }
    setState(() {
      _baseUrl = normalized;
      _apiClient = ApiClient(baseUrl: _baseUrl);
      _projects = null;
      _errorMessage = null;
    });
    _refreshProjects();
  }

  Future<void> _refreshProjects() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final list = await _apiClient.getProjects();
      setState(() {
        _projects = list;
        _errorMessage = null;
      });
    } catch (e) {
      setState(() {
        _errorMessage = e.toString();
        _projects = null;
      });
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  Future<void> _selectProject(ProjectSummary project) async {
    if (_isNavigating) return;
    setState(() => _isNavigating = true);

    try {
      ref.read(controllerUrlProvider.notifier).state = _baseUrl;
      ref.read(activeProjectProvider.notifier).state = project;
      
      // Navigate to Page 2 (Project Console Screen)
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => const ProjectConsoleScreen(),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to open project console: $e'),
          backgroundColor: const Color(0xFFF38BA8),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isNavigating = false);
      }
    }
  }

  void _showSettingsDialog() {
    final controller = TextEditingController(text: _baseUrl);
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1E1E2E),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              Icon(LucideIcons.settings, color: const Color(0xFF89B4FA)),
              const SizedBox(width: 8),
              const Text(
                'Controller Connection',
                style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Enter the IP address or host URL of the RoboPlatform FastAPI backend controller:',
                style: TextStyle(color: Color(0xFFCDD6F4), fontSize: 13),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: controller,
                style: const TextStyle(color: Colors.white, fontFamily: 'monospace'),
                decoration: const InputDecoration(
                  labelText: 'Server Base URL',
                  labelStyle: TextStyle(color: Color(0xFFCDD6F4)),
                  hintText: 'e.g. http://192.168.1.100:8000',
                  hintStyle: TextStyle(color: Colors.grey),
                  enabledBorder: OutlineInputBorder(
                    borderSide: BorderSide(color: Color(0xFF313244)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderSide: BorderSide(color: Color(0xFF89B4FA)),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              child: const Text('CANCEL', style: TextStyle(color: Colors.grey)),
              onPressed: () => Navigator.pop(context),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF89B4FA),
              ),
              onPressed: () {
                _updateBaseUrl(controller.text);
                Navigator.pop(context);
              },
              child: const Text('CONNECT', style: TextStyle(color: Color(0xFF11111B), fontWeight: FontWeight.bold)),
            )
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isTablet = MediaQuery.of(context).size.width >= 600;
    
    return Scaffold(
      backgroundColor: const Color(0xFF11111B),
      body: Stack(
        children: [
          // Main Body
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              key: const ValueKey('project_list_body'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header section
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'ROBOPLATFORM',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 24,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 2.0,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: const BoxDecoration(
                                  color: Color(0xFFA6E3A1),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'Connected to: $_baseUrl',
                                style: const TextStyle(color: Colors.grey, fontSize: 12),
                              ),
                            ],
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          IconButton(
                            icon: Icon(LucideIcons.refreshCw, color: const Color(0xFFCDD6F4)),
                            onPressed: _isLoading ? null : _refreshProjects,
                            tooltip: 'Refresh Project List',
                          ),
                          const SizedBox(width: 8),
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF313244),
                              side: const BorderSide(color: Color(0xFF45475A)),
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            icon: Icon(LucideIcons.settings, color: Colors.white, size: 16),
                            label: const Text('SERVER SETTINGS', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                            onPressed: _showSettingsDialog,
                          ),
                        ],
                      )
                    ],
                  ),
                  const SizedBox(height: 32),
                  const Text(
                    'Available Automation Modules',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 16),
                  // Project list content
                  Expanded(
                    child: _buildMainContent(isTablet),
                  ),
                ],
              ),
            ),
          ),
          
          // Navigation loading overlay
          if (_isNavigating)
            Container(
              color: Colors.black.withOpacity(0.6),
              child: const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(color: Color(0xFF89B4FA)),
                    SizedBox(height: 16),
                    Text(
                      'Downloading Project Manifest & 3D Assets...',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            )
        ],
      ),
    );
  }

  Widget _buildMainContent(bool isTablet) {
    if (_isLoading) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(color: Color(0xFF89B4FA)),
            SizedBox(height: 16),
            Text(
              'Scanning local controller network...',
              style: TextStyle(color: Colors.grey),
            ),
          ],
        ),
      );
    }

    if (_errorMessage != null) {
      return Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 500),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: const Color(0xFF1E1E2E),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFF38BA8).withOpacity(0.3)),
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(LucideIcons.unplug, size: 48, color: const Color(0xFFF38BA8)),
                const SizedBox(height: 16),
                const Text(
                  'Controller Connection Failed',
                  style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text(
                  'Could not retrieve registered projects from the backend controller. Make sure the server is running and reachable.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey[400], fontSize: 13),
                ),
                const SizedBox(height: 8),
                Container(
                  constraints: const BoxConstraints(maxHeight: 120),
                  padding: const EdgeInsets.all(12),
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: const Color(0xFF11111B),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: SingleChildScrollView(
                    child: Text(
                      _errorMessage!,
                      style: const TextStyle(color: Color(0xFFF38BA8), fontFamily: 'monospace', fontSize: 11),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF313244)),
                      onPressed: _showSettingsDialog,
                      child: const Text('EDIT SERVER IP', style: TextStyle(color: Colors.white)),
                    ),
                    const SizedBox(width: 12),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF89B4FA)),
                      onPressed: _refreshProjects,
                      child: const Text('RETRY CONNECTION', style: TextStyle(color: Color(0xFF11111B), fontWeight: FontWeight.bold)),
                    ),
                  ],
                )
              ],
            ),
          ),
        ),
      );
    }

    final projects = _projects;
    if (projects == null || projects.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(LucideIcons.folderOpen, size: 48, color: const Color(0xFFBAC2DE)),
            const SizedBox(height: 16),
            const Text(
              'No Projects Configured',
              style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'Upload project manifests via the REST API or configure projects on the server.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF89B4FA)),
              onPressed: _refreshProjects,
              child: const Text('REFRESH', style: TextStyle(color: Color(0xFF11111B), fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      );
    }

    return GridView.builder(
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: isTablet ? 3 : 2,
        crossAxisSpacing: 16,
        mainAxisSpacing: 16,
        childAspectRatio: 1.3,
      ),
      itemCount: projects.length,
      itemBuilder: (context, index) {
        final project = projects[index];
        return _buildProjectCard(project);
      },
    );
  }

  Widget _buildProjectCard(ProjectSummary project) {
    Color statusColor;
    String statusText;
    switch (project.status) {
      case ProjectStatus.running:
        statusColor = const Color(0xFFA6E3A1);
        statusText = 'RUNNING';
        break;
      case ProjectStatus.starting:
        statusColor = const Color(0xFFF9E2AF);
        statusText = 'STARTING';
        break;
      case ProjectStatus.stopping:
        statusColor = const Color(0xFFFAB387);
        statusText = 'STOPPING';
        break;
      case ProjectStatus.error:
        statusColor = const Color(0xFFF38BA8);
        statusText = 'FAULT';
        break;
      case ProjectStatus.idle:
      default:
        statusColor = Colors.grey;
        statusText = 'IDLE';
        break;
    }

    return Card(
      color: const Color(0xFF1E1E2E),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFF313244)),
      ),
      elevation: 4,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _selectProject(project),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top row: robot icon + status
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF313244),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(LucideIcons.bot, color: const Color(0xFF89B4FA), size: 20),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: statusColor.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: statusColor.withOpacity(0.3)),
                    ),
                    child: Text(
                      statusText,
                      style: TextStyle(
                        color: statusColor,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              // Name and description
              Text(
                project.name.toUpperCase(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.5,
                ),
              ),
              const Spacer(),
              // Details
              Row(
                children: [
                  Icon(LucideIcons.pocketKnife, color: Colors.grey, size: 12),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      'Arm: ${project.robotModel}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.grey, fontSize: 11),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Icon(LucideIcons.hand, color: Colors.grey, size: 12),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      'Tool: ${project.endEffector}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.grey, fontSize: 11),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
