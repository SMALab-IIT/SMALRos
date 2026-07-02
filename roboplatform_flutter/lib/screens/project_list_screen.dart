// lib/screens/project_list_screen.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../models/project.dart';
import '../models/runtime_status.dart';
import '../services/providers.dart';

class ProjectListScreen extends ConsumerStatefulWidget {
  const ProjectListScreen({super.key});

  @override
  ConsumerState<ProjectListScreen> createState() => _ProjectListScreenState();
}

class _ProjectListScreenState extends ConsumerState<ProjectListScreen> {
  bool _isNavigating = false;

  Future<void> _selectProject(ProjectSummary project) async {
    if (_isNavigating) return;
    setState(() => _isNavigating = true);

    try {
      ref.read(activeProjectProvider.notifier).state = project;
      
      // Switch active tab to Project Console
      if (!mounted) return;
      ref.read(pendantTabProvider.notifier).state = PendantTab.console;
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to load project: $e'),
          backgroundColor: const Color(0xFFC0392B),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isNavigating = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isTablet = MediaQuery.of(context).size.width >= 600;
    final projectsAsync = ref.watch(projectsListProvider);
    final runtimeStatusAsync = ref.watch(runtimeStatusProvider);
    final baseUrl = ref.watch(controllerUrlProvider);
    
    // Theme Colors
    final isDarkMode = ref.watch(isDarkModeProvider);
    final bgColor = isDarkMode ? const Color(0xFF121212) : const Color(0xFFF4F4F6);
    final cardColor = isDarkMode ? const Color(0xFF1A1A1A) : const Color(0xFFFFFFFF);
    final textColor = isDarkMode ? Colors.white : const Color(0xFF121212);
    final subtextColor = isDarkMode ? Colors.grey : const Color(0xFF555555);
    final borderColor = isDarkMode ? const Color(0xFF282828) : const Color(0xFFD2D2D6);

    return Scaffold(
      backgroundColor: bgColor,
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
                          Text(
                            'ROBOPLATFORM',
                            style: TextStyle(
                              color: textColor,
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
                                  color: Color(0xFF2EA85C),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'Connected to: $baseUrl',
                                style: TextStyle(color: subtextColor, fontSize: 12),
                              ),
                            ],
                          ),
                        ],
                      ),
                      IconButton(
                        icon: Icon(LucideIcons.refreshCw, color: textColor),
                        onPressed: () {
                          ref.invalidate(projectsListProvider);
                          ref.invalidate(runtimeStatusProvider);
                        },
                        tooltip: 'Refresh Project List',
                      ),
                    ],
                  ),
                  const SizedBox(height: 32),
                  Text(
                    'Available Automation Modules',
                    style: TextStyle(
                      color: textColor,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 16),
                  // Project list content
                  Expanded(
                    child: projectsAsync.when(
                      loading: () => const Center(
                        child: CircularProgressIndicator(color: Color(0xFFD92B2B)),
                      ),
                      error: (err, stack) => Center(
                        child: Text(
                          'Connection lost: $err',
                          style: const TextStyle(color: Color(0xFFC0392B)),
                        ),
                      ),
                      data: (projects) {
                        if (projects.isEmpty) {
                          return Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(LucideIcons.folderOpen, size: 48, color: subtextColor),
                                const SizedBox(height: 16),
                                Text(
                                  'No Projects Configured',
                                  style: TextStyle(color: textColor, fontSize: 16, fontWeight: FontWeight.bold),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Upload project manifests via the REST API or configure projects on the server.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: subtextColor),
                                ),
                              ],
                            ),
                          );
                        }
                        
                        // Determine the active project ID from the live websocket status or static state
                        final runtimeStatus = runtimeStatusAsync.value;
                        String? runningProjectId;
                        
                        if (runtimeStatus != null && runtimeStatus.state != RuntimeState.idle) {
                          runningProjectId = runtimeStatus.projectId;
                        } else {
                          for (final p in projects) {
                            if (p.status != ProjectStatus.idle) {
                              runningProjectId = p.id;
                              break;
                            }
                          }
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
                            final isLocked = runningProjectId != null && project.id != runningProjectId;
                            final isActive = runningProjectId != null && project.id == runningProjectId;

                            return ProjectCard(
                              project: project,
                              isLocked: isLocked,
                              isActive: isActive,
                              cardColor: cardColor,
                              borderColor: borderColor,
                              textColor: textColor,
                              subtextColor: subtextColor,
                              isDarkMode: isDarkMode,
                              onTap: () => _selectProject(project),
                            );
                          },
                        );
                      },
                    ),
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
                    CircularProgressIndicator(color: Color(0xFFD92B2B)),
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
}

class ProjectCard extends StatefulWidget {
  final ProjectSummary project;
  final bool isLocked;
  final bool isActive;
  final Color cardColor;
  final Color borderColor;
  final Color textColor;
  final Color subtextColor;
  final bool isDarkMode;
  final VoidCallback onTap;

  const ProjectCard({
    super.key,
    required this.project,
    required this.isLocked,
    required this.isActive,
    required this.cardColor,
    required this.borderColor,
    required this.textColor,
    required this.subtextColor,
    required this.isDarkMode,
    required this.onTap,
  });

  @override
  State<ProjectCard> createState() => _ProjectCardState();
}

class _ProjectCardState extends State<ProjectCard> with TickerProviderStateMixin {
  late AnimationController _shakeController;
  late Animation<double> _shakeAnimation;
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    
    // Shake animation setup for locked clicks
    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _shakeAnimation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween<double>(begin: 0.0, end: 8.0), weight: 1),
      TweenSequenceItem(tween: Tween<double>(begin: 8.0, end: -8.0), weight: 2),
      TweenSequenceItem(tween: Tween<double>(begin: -8.0, end: 8.0), weight: 2),
      TweenSequenceItem(tween: Tween<double>(begin: 8.0, end: -4.0), weight: 2),
      TweenSequenceItem(tween: Tween<double>(begin: -4.0, end: 4.0), weight: 2),
      TweenSequenceItem(tween: Tween<double>(begin: 4.0, end: 0.0), weight: 1),
    ]).animate(CurvedAnimation(parent: _shakeController, curve: Curves.easeInOut));

    // Pulsing outline animation for active project
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
    _pulseAnimation = Tween<double>(begin: 0.4, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    if (widget.isActive) {
      _pulseController.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(covariant ProjectCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive != oldWidget.isActive) {
      if (widget.isActive) {
        _pulseController.repeat(reverse: true);
      } else {
        _pulseController.stop();
      }
    }
  }

  @override
  void dispose() {
    _shakeController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  void _triggerShake() {
    _shakeController.forward(from: 0.0);
  }

  @override
  Widget build(BuildContext context) {
    Color statusColor;
    String statusText;
    switch (widget.project.status) {
      case ProjectStatus.running:
        statusColor = const Color(0xFF2EA85C);
        statusText = 'RUNNING';
        break;
      case ProjectStatus.starting:
        statusColor = const Color(0xFFFF9F1C);
        statusText = 'STARTING';
        break;
      case ProjectStatus.stopping:
        statusColor = widget.isDarkMode ? const Color(0xFFFAB387) : const Color(0xFFE28413);
        statusText = 'STOPPING';
        break;
      case ProjectStatus.error:
        statusColor = const Color(0xFFC0392B);
        statusText = 'FAULT';
        break;
      case ProjectStatus.idle:
      default:
        statusColor = Colors.grey;
        statusText = 'IDLE';
        break;
    }

    return AnimatedBuilder(
      animation: Listenable.merge([_shakeController, _pulseController]),
      builder: (context, child) {
        return Transform.translate(
          offset: Offset(_shakeAnimation.value, 0.0),
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 300),
            opacity: widget.isLocked ? 0.45 : 1.0,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                boxShadow: widget.isActive
                    ? [
                        BoxShadow(
                          color: const Color(0xFFD92B2B).withOpacity(0.18 * _pulseAnimation.value),
                          blurRadius: 12.0 * _pulseAnimation.value,
                          spreadRadius: 2.0 * _pulseAnimation.value,
                        )
                      ]
                    : null,
              ),
              child: Card(
                color: widget.cardColor,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(
                    color: widget.isActive
                        ? const Color(0xFFD92B2B).withOpacity(_pulseAnimation.value)
                        : widget.borderColor,
                    width: widget.isActive ? 2.2 : 1.0,
                  ),
                ),
                elevation: widget.isActive ? 8 : 4,
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: widget.isLocked
                      ? () {
                          _triggerShake();
                          ScaffoldMessenger.of(context).clearSnackBars();
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Row(
                                children: [
                                  const Icon(LucideIcons.lock, color: Colors.white, size: 16),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Cannot open "${widget.project.name.toUpperCase()}". Another module is running!',
                                      style: const TextStyle(fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                ],
                              ),
                              backgroundColor: const Color(0xFFD92B2B),
                              duration: const Duration(seconds: 2),
                            ),
                          );
                        }
                      : widget.onTap,
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Top row: robot icon + status / lock
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: const Color(0xFFD92B2B).withOpacity(0.1),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(LucideIcons.bot, color: Color(0xFFD92B2B), size: 20),
                            ),
                            if (widget.isLocked)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.grey.withOpacity(0.1),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: Colors.grey.withOpacity(0.3)),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(LucideIcons.lock, color: Colors.grey, size: 10),
                                    const SizedBox(width: 4),
                                    const Text(
                                      'LOCKED',
                                      style: TextStyle(
                                        color: Colors.grey,
                                        fontSize: 9,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            else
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
                        // Name
                        Text(
                          widget.project.name.toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: widget.textColor,
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const Spacer(),
                        // Details
                        Row(
                          children: [
                            Icon(LucideIcons.pocketKnife, color: widget.subtextColor, size: 12),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                'Arm: ${widget.project.robotModel}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: widget.subtextColor, fontSize: 11),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Icon(LucideIcons.hand, color: widget.subtextColor, size: 12),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                'Tool: ${widget.project.endEffector}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: widget.subtextColor, fontSize: 11),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
