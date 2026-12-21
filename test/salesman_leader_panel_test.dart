import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ozie/core/api_client.dart';
import 'package:ozie/core/models.dart';
import 'package:ozie/core/push_service.dart';
import 'package:ozie/core/router.dart';
import 'package:ozie/screens/distributor/core/distributor_models.dart';
import 'package:ozie/screens/distributor/manage/manage_models.dart';
import 'package:ozie/screens/distributor/manage/retailer_form_models.dart';
import 'package:ozie/screens/salesman/salesman_models.dart';
import 'package:ozie/screens/salesman_leader/leader_assign_task_screen.dart';
import 'package:ozie/screens/salesman_leader/leader_live_track_screen.dart';
import 'package:ozie/screens/salesman_leader/leader_report_screen.dart';
import 'package:ozie/screens/salesman_leader/leader_review_forms_screen.dart';
import 'package:ozie/screens/salesman_leader/leader_salesman_detail_screen.dart';
import 'package:ozie/screens/salesman_leader/leader_salesmen_screen.dart';
import 'package:ozie/screens/salesman_leader/leader_task_history_screen.dart';
import 'package:ozie/screens/salesman_leader/salesman_leader_home_tab.dart';
import 'package:ozie/screens/salesman_leader/salesman_leader_models.dart';
import 'package:ozie/screens/salesman_leader/salesman_leader_service.dart';
import 'package:ozie/screens/salesman_leader/salesman_leader_shell.dart';
import 'package:ozie/screens/splash_screen.dart';

void main() {
  const leaderSession = Session(
    user: AppUser(
      id: 21,
      name: 'Sandeep Deshmukh',
      email: 'sandeep@example.com',
      mobile: '9876543211',
      userType: 'sales_team_leader',
    ),
    nextScreen: 'dashboard',
    inquirySubmitted: false,
    retailerFormFilled: 0,
  );

  test('screenFor routes sales_team_leader to SalesmanLeaderShell', () {
    expect(screenFor(leaderSession), isA<SalesmanLeaderShell>());
    expect(
      PushService.notificationsRoute,
      SalesmanLeaderService.notificationsRoute,
    );
  });

  test('SalesmanLeaderService exposes team-leader route constants', () {
    expect(
      SalesmanLeaderService.assignTasksRoute,
      'v1/team-leader/assign-tasks',
    );
    expect(
      SalesmanLeaderService.updateTaskStatusRoute,
      'v1/team-leader/tasks/status',
    );
    expect(
      SalesmanLeaderService.taskHistoryRoute,
      'v1/team-leader/task-history',
    );
    expect(
      SalesmanLeaderService.salesmanDetailsRoute,
      'v1/team-leader/salesman-details',
    );
    expect(
      SalesmanLeaderService.manageSalesmenRoute,
      'v1/team-leader/manage-salesmen',
    );
    expect(
      SalesmanLeaderService.salesmanPageRoute,
      'v1/team-leader/salesman-page',
    );
    expect(
      SalesmanLeaderService.reviewFormsRoute,
      'v1/team-leader/review-forms',
    );
    expect(
      SalesmanLeaderService.vendorReviewRoute,
      'v1/team-leader/vendor-review',
    );
    expect(formatIsoWeekSelection('2026-12-11'), '2026-W50');
    expect(formatIsoWeekSelection('2026-12-15'), '2026-W51');
    expect(formatIsoWeekSelection('2025-12-29'), '2026-W01');
    expect(formatIsoWeekSelection('2027-01-01'), '2026-W53');

    final payload = buildWeeklyRoutePayload(
      salesmanId: 29,
      weekSelection: '2026-W51',
      days: const [
        WeeklyBeatDayInput(
          dayNumber: 1,
          dayName: 'Monday',
          retailerIds: [42, 43],
          priority: 'high',
          notes: 'Collect payment',
        ),
      ],
      shopNames: const {42: 'Metro Mart', 43: 'City Wines'},
    );
    expect(payload['action'], 'assign_weekly_route');
    expect(payload['salesman_id'], 29);
    expect(payload['week_selection'], '2026-W51');
    expect((payload['route'] as Map)['1'], [42, 43]);
    expect((payload['priority'] as Map)['1'], 'high');
    expect((payload['notes'] as Map)['1'], 'Collect payment');
    expect(payload['selected_shop_ids'], [42, 43]);
    expect((payload['tasks'] as List).length, 2);
  });

  test('LeaderDashboardData and LeaderTaskPage parse flexible JSON shapes', () {
    final dash = LeaderDashboardData.fromJson({
      'today_overview': {
        'visits': 14,
        'orders': 9,
        'collection': 45200,
        'date': '2026-12-11',
      },
      'pending_forms_count': 36,
      'notifications': {'unread_count': 13},
      'active_salesmen': 8,
      'total_tasks': 22,
    });

    expect(dash.todayOverview.visitsCount, 14);
    expect(dash.todayOverview.ordersCount, 9);
    expect(dash.todayOverview.collectionAmount, 45200);
    expect(dash.pendingFormsCount, 36);
    expect(dash.unreadNotifications, 13);
    expect(dash.activeSalesmenCount, 8);
    expect(dash.totalTasksCount, 22);

    final tasks = LeaderTaskPage.fromJson({
      'tasks': [
        {
          'id': 5,
          'salesman_id': 2,
          'salesman_name': 'Amit Verma',
          'shop_name': 'Shree Ganesh Wines',
          'title': 'Collect payment',
          'priority': 'high',
          'status': 'pending',
          'due_date': '2026-12-11',
        },
      ],
      'pagination': {'total': 1, 'current_page': 1, 'total_pages': 1},
    });
    expect(tasks.tasks.length, 1);
    expect(tasks.tasks.first.salesmanName, 'Amit Verma');
    expect(tasks.tasks.first.priority, 'high');

    final teamTasks = LeaderTaskPage.fromJson({
      'task_history': [
        {
          'task_id': 9,
          'salesman_id': 29,
          'salesman_name': 'Ravi Kumar',
          'vendor_name': 'Kiran Traders',
          'task_title': 'Follow up invoice',
          'task_priority': 'medium',
          'task_status': 'in progress',
        },
      ],
    });
    expect(teamTasks.tasks.length, 1);
    expect(teamTasks.tasks.first.id, 9);
    expect(teamTasks.tasks.first.status, 'in_progress');
    expect(teamTasks.tasks.first.title, 'Follow up invoice');

    final vendorForms = RetailerFormPage.fromJson({
      'vendors': [
        {
          'id': 12,
          'shop_name': 'Om Wines',
          'vendor_name': 'Rakesh',
          'mobile': '9811112222',
          'review_status': 'pending',
          'status': 'pending',
        },
      ],
    });
    expect(vendorForms.forms.length, 1);
    expect(vendorForms.forms.first.vendorName, 'Rakesh');
    expect(vendorForms.forms.first.contact, '9811112222');
    expect(vendorForms.forms.first.tlStatus, 'pending');

    final salesmanPage = SalesmanPage.fromJson({
      'counts': {
        'total_salesmen': 3,
        'active_salesmen': 2,
        'inactive_salesmen': 1,
      },
      'team': [
        {
          'salesman_id': 29,
          'salesman_code': 'SM-029',
          'salesman_name': 'Karan Joshi',
          'contact_number': '9812345678',
          'designation': 'Area Executive',
          'beat_route': 'RT-MUM-01',
          'total_retailers': 16,
          'visits_today': 5,
          'today_collection': 8500,
          'status': 'active',
        },
      ],
      'pagination': {'current_page': 1, 'total_pages': 2, 'total_items': 3},
    });
    expect(salesmanPage.teamTotal, 3);
    expect(salesmanPage.active, 2);
    expect(salesmanPage.inactive, 1);
    expect(salesmanPage.page.page, 1);
    expect(salesmanPage.page.totalPages, 2);
    expect(salesmanPage.items.length, 1);
    expect(salesmanPage.items.first.id, 29);
    expect(salesmanPage.items.first.code, 'SM-029');
    expect(salesmanPage.items.first.name, 'Karan Joshi');
    expect(salesmanPage.items.first.postName, 'Area Executive');
    expect(salesmanPage.items.first.beatRoute, 'RT-MUM-01');
    expect(salesmanPage.items.first.assignedRetailers, 16);
    expect(salesmanPage.items.first.todayVisits, 5);
    expect(salesmanPage.items.first.todayCollections, 8500);
  });

  testWidgets(
      'SalesmanLeaderShell renders Ozie header, 6 dashboard tiles, Today Overview, AI Voice Ordering banner, and PillBottomNav',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: SalesmanLeaderShell(session: leaderSession),
      ),
    );
    await tester.pump();

    // Same header as other dashboards
    expect(find.text('Ozie'), findsOneWidget);

    // Location banner removed
    expect(find.text('Turn on location'), findsNothing);
    expect(find.text('Enable'), findsNothing);

    // 6 Quick Action Tiles
    expect(find.text('Live Track'), findsOneWidget);
    expect(find.text('Salesman Tracking'), findsOneWidget);
    expect(find.text('Salesmen'), findsOneWidget);
    expect(find.text('Manage Salesman'), findsOneWidget);
    expect(find.text('Assign Tasks'), findsOneWidget);
    expect(find.text('Plan Visits'), findsOneWidget);
    expect(find.text('DSR Visit'), findsOneWidget);
    expect(find.text('Daily Visit Report'), findsOneWidget);
    expect(find.text('Task History'), findsOneWidget);
    expect(find.text('Salesman Tasks'), findsOneWidget);
    expect(find.text('Review Forms'), findsOneWidget);

    // Footer tabs (Salesman Details replaced with Report)
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Report'), findsOneWidget);
    expect(find.text('Salesman Details'), findsNothing);
    expect(find.text('DSR'), findsNothing);
    expect(find.text('Schemes'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);

    // Tapping Report tab switches to embedded LeaderReportScreen
    await tester.tap(find.text('Report'));
    await tester.pump();
    expect(find.text('Report'), findsNWidgets(2));
    expect(find.byType(LeaderReportScreen), findsOneWidget);

    // Switch back to Home for overview assertions
    await tester.tap(find.text('Home'));
    await tester.pump();

    // Scroll to Today's Overview and AI Voice Ordering banner
    await tester.drag(find.byType(ListView).first, const Offset(0, -350));
    await tester.pump();

    expect(find.text("Today's Overview"), findsOneWidget);
    expect(find.text('VISITS'), findsOneWidget);
    expect(find.text('ORDERS'), findsOneWidget);
    expect(find.text('COLLECTION'), findsOneWidget);
    expect(find.text('AI VOICE ORDERING'), findsOneWidget);
    expect(find.text('Order Fast with AI Voice Ordering'), findsOneWidget);

    // Let pending timers settle cleanly.
    await tester.pump(const Duration(seconds: 31));
  });

  testWidgets(
      'SalesmanLeaderHomeTab displays pending forms badge and hides location banner',
      (tester) async {
    const data = LeaderDashboardData(
      todayOverview: LeaderTodayOverview(
        visitsCount: 12,
        ordersCount: 7,
        collectionAmount: 18500,
        date: '2026-12-11',
      ),
      pendingFormsCount: 36,
      unreadNotifications: 13,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SalesmanLeaderHomeTab(
            session: leaderSession,
            initialDashboard: data,
            onOpenDsr: () {},
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Turn on location'), findsNothing);
    expect(find.text('36 Pending'), findsOneWidget);
    expect(find.text('36'), findsOneWidget);

    await tester.drag(find.byType(ListView).first, const Offset(0, -350));
    await tester.pump();

    expect(find.text('12'), findsOneWidget);
    expect(find.text('7'), findsOneWidget);
    expect(find.text('₹18,500'), findsOneWidget);
  });

  testWidgets('Salesman Leader sub-screens render cleanly with provided data',
      (tester) async {
    // 1. Live Track
    await tester.pumpWidget(
      const MaterialApp(
        home: LeaderLiveTrackScreen(
          initialData: SalesmanListResult(
            salesmen: [
              SalesmanLive(
                id: 1,
                userId: 101,
                name: 'Rahul Sharma',
                status: 'moving',
                speed: 24,
                lastActive: 'Just now',
              ),
            ],
            moving: 1,
            stop: 0,
            offline: 2,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Live Track'), findsOneWidget);
    expect(find.text('Rahul Sharma'), findsOneWidget);
    expect(find.text('Moving'), findsNWidgets(2));
    // Cancel periodic timer by pumping past disposal on next screen
    await tester.pumpWidget(const SizedBox.shrink());

    // 2. Salesmen
    await tester.pumpWidget(
      const MaterialApp(
        home: LeaderSalesmenScreen(
          initialPage: SalesmanPage(
            total: 1,
            teamTotal: 5,
            active: 4,
            inactive: 1,
            items: [
              SalesmanItem(
                id: 10,
                name: 'Vikram Singh',
                mobile: '9876500001',
                city: 'Pune',
                status: 'active',
                assignedRetailers: 18,
                todayVisits: 4,
                todayCollections: 12000,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Salesmen'), findsOneWidget);
    expect(find.text('Vikram Singh'), findsOneWidget);
    expect(find.text('18 Retailers'), findsOneWidget);

    // 3. Assign Task (Weekly Route Plan: Plan Route, Today, Completed, Map View + multi-shop selection)
    String? submittedWeek;
    List<int>? submittedMondayShops;
    await tester.pumpWidget(
      MaterialApp(
        home: LeaderAssignTaskScreen(
          enableMapWidget: false,
          initialSalesmen: const [
            SalesmanItem(id: 10, name: 'Vikram Singh'),
          ],
          initialRetailers: const [
            SalesmanAddress(
              retailerId: 42,
              shopName: 'Metro Mart',
              ownerName: 'Ramesh',
              contactNumber: '9999999999',
              fullAddress: 'MG Road',
              areaLocality: 'Camp',
              city: 'Pune',
              state: 'Maharashtra',
              pincode: '411001',
              latitude: 18.5,
              longitude: 73.8,
              outletType: 'Retail',
              finalStatus: 'approved',
              tlReviewStatus: 'approved',
            ),
            SalesmanAddress(
              retailerId: 43,
              shopName: 'Royal Wines',
              ownerName: 'Suresh',
              contactNumber: '8888888888',
              fullAddress: 'FC Road',
              areaLocality: 'Deccan',
              city: 'Pune',
              state: 'Maharashtra',
              pincode: '411004',
              latitude: 18.52,
              longitude: 73.84,
              outletType: 'Retail',
              finalStatus: 'approved',
              tlReviewStatus: 'approved',
            ),
          ],
          initialTasks: [
            LeaderTask(
              id: 101,
              title: 'Visit Metro Mart',
              shopName: 'Metro Mart',
              salesmanName: 'Vikram Singh',
              priority: 'high',
              status: 'pending',
              dueDate: DateTime.now(),
            ),
            const LeaderTask(
              id: 102,
              title: 'Visit Royal Wines',
              shopName: 'Royal Wines',
              salesmanName: 'Vikram Singh',
              priority: 'medium',
              status: 'completed',
            ),
          ],
          onSubmitWeeklyRoute: ({
            required salesmanId,
            required weekSelection,
            required days,
            shopNames = const {},
          }) async {
            submittedWeek = weekSelection;
            submittedMondayShops = days.first.retailerIds;
            return 'Weekly route assigned';
          },
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Assign Tasks'), findsOneWidget);
    expect(find.text('Geo & Beat Routing'), findsOneWidget);
    expect(find.text('Plan Route'), findsOneWidget);
    expect(find.text('Today (1)'), findsOneWidget);
    expect(find.text('Completed (1)'), findsOneWidget);
    expect(find.text('Map View'), findsOneWidget);

    // Switch to Today, Completed, and Map View tabs
    await tester.tap(find.text('Today (1)'));
    await tester.pump();
    expect(find.text('Visit Metro Mart'), findsOneWidget);

    await tester.tap(find.text('Completed (1)'));
    await tester.pump();
    expect(find.text('Visit Royal Wines'), findsOneWidget);

    await tester.tap(find.text('Map View'));
    await tester.pump();
    expect(find.text('Route Stops (2)'), findsOneWidget);

    // Switch back to Plan Route, select multiple shops on Monday, and submit
    await tester.tap(find.text('Plan Route'));
    await tester.pump();
    await tester.tap(find.text('Select shops for Monday'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Metro Mart'));
    await tester.tap(find.text('Royal Wines'));
    await tester.pump();
    await tester.tap(find.text('Done (2 selected)'));
    await tester.pumpAndSettle();

    final submitFinder = find.text('Assign Weekly Route (1 days · 2 shops)');
    await tester.drag(find.byType(ListView).first, const Offset(0, -800));
    await tester.pump();
    await tester.ensureVisible(submitFinder);
    await tester.tap(submitFinder);
    await tester.pumpAndSettle();
    expect(submittedWeek, isNotNull);
    expect(submittedMondayShops, [42, 43]);

    // 4. Task History, View Details & Update Task Status
    int? updatedTaskId;
    String? updatedStatus;
    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        home: LeaderTaskHistoryScreen(
          initialPage: LeaderTaskPage(
            total: 1,
            tasks: [
              LeaderTask.fromJson(const {
                'id': 1,
                'salesman_id': 29,
                'salesman_name': 'Vikram Singh',
                'retailer_id': 42,
                'shop_name': 'Metro Mart',
                'title': 'Collect payment',
                'priority': 'high',
                'status': 'pending',
                'week_selection': '2026-W51',
                'notes': 'Collect overdue invoice',
              }),
            ],
          ),
          onUpdateStatus: ({required taskId, required status}) async {
            updatedTaskId = taskId;
            updatedStatus = status;
            return 'Status updated';
          },
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Task History'), findsOneWidget);
    expect(find.text('Collect payment'), findsOneWidget);
    expect(find.text('HIGH PRIORITY'), findsOneWidget);
    expect(find.text('View Details'), findsOneWidget);

    await tester.tap(find.text('View Details'));
    await tester.pumpAndSettle();
    expect(find.text('ADDITIONAL DETAILS'), findsOneWidget);
    expect(find.text('2026-W51'), findsOneWidget);
    expect(find.text('Collect overdue invoice'), findsAtLeastNWidgets(1));
    await tester.tap(find.byIcon(Icons.close_rounded).last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Update Status'));
    await tester.pumpAndSettle();
    expect(find.text('Update Task Status'), findsOneWidget);
    await tester.tap(find.text('Completed').last);
    await tester.pumpAndSettle();
    expect(updatedTaskId, 1);
    expect(updatedStatus, 'completed');

    // 5. Review Forms (All / Reviewed / Pending filters + Complete View Details)
    await tester.pumpWidget(
      MaterialApp(
        home: LeaderReviewFormsScreen(
          initialPage: RetailerFormPage(
            forms: [
              RetailerForm.fromJson(const {
                'id': 88,
                'shop_name': 'Royal Beverages',
                'license_vendor_name': 'Suresh Patil',
                'license_number': 'LIC-8801',
                'contact_number': '9822001122',
                'city': 'Nashik',
                'state': 'Maharashtra',
                'outlet_type': 'Retail',
                'most_selling_brands': '["Brand A"]',
                'stock_holding_capacity': 4,
                'tl_review_status': 'pending',
                'final_status': 'pending',
                'salesman_name': 'Vikram Singh',
                'average_score': '4.2',
              }),
              RetailerForm.fromJson(const {
                'id': 89,
                'shop_name': 'Tester Shop',
                'license_vendor_name': 'Amit Kumar',
                'contact_number': '9990303776',
                'city': 'Delhi',
                'state': 'Delhi',
                'tl_review_status': 'reviewed',
                'final_status': 'approved',
                'average_score': '3.00',
                'tl_suggested_credit_limit': 20000,
              }),
            ],
            total: 2,
          ),
          loader: ({
            int page = 1,
            int limit = 25,
            String search = '',
            String status = '',
          }) async =>
              RetailerFormPage(
            forms: [
              RetailerForm.fromJson(const {
                'id': 88,
                'shop_name': 'Royal Beverages',
                'license_vendor_name': 'Suresh Patil',
                'license_number': 'LIC-8801',
                'contact_number': '9822001122',
                'city': 'Nashik',
                'state': 'Maharashtra',
                'outlet_type': 'Retail',
                'most_selling_brands': '["Brand A"]',
                'stock_holding_capacity': 4,
                'tl_review_status': 'pending',
                'final_status': 'pending',
                'salesman_name': 'Vikram Singh',
                'average_score': '4.2',
              }),
              RetailerForm.fromJson(const {
                'id': 89,
                'shop_name': 'Tester Shop',
                'license_vendor_name': 'Amit Kumar',
                'contact_number': '9990303776',
                'city': 'Delhi',
                'state': 'Delhi',
                'tl_review_status': 'reviewed',
                'final_status': 'approved',
                'average_score': '3.00',
                'tl_suggested_credit_limit': 20000,
              }),
            ],
            total: 2,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Review Forms'), findsOneWidget);
    expect(find.text('Royal Beverages'), findsOneWidget);
    expect(find.text('Tester Shop'), findsOneWidget);
    expect(find.text('Submitted by Vikram Singh'), findsOneWidget);

    await tester.tap(find.text('Reviewed').at(1));
    await tester.pump();
    expect(find.text('Tester Shop'), findsOneWidget);
    expect(find.text('Royal Beverages'), findsNothing);

    await tester.tap(find.text('Pending').at(1));
    await tester.pump();
    expect(find.text('Royal Beverages'), findsOneWidget);
    expect(find.text('Tester Shop'), findsNothing);

    await tester.tap(find.text('View Details'));
    await tester.pumpAndSettle();
    expect(find.text('SHOP & CONTACT DETAILS'), findsOneWidget);
    expect(find.text('BUSINESS & BRAND SURVEY'), findsOneWidget);
    expect(find.text('EVALUATION SCORES'), findsOneWidget);
    expect(find.text('LIC-8801'), findsOneWidget);
  });

  testWidgets('LeaderSalesmanDetailScreen renders complete API structure even with zero counts',
      (tester) async {
    final zeroDetail = LeaderSalesmanDetail.fromJson({
      'leader': {'id': 1, 'user_id': 38, 'name': 'Samir Dewan'},
      'salesman_id': 42,
      'salesman_profile_id': 42,
      'salesman_user_id': 102,
      'detail': {
        'profile': {
          'id': 42,
          'team_leader_id': 1,
          'user_id': 102,
          'name': 'abhishek tester',
          'address': 'C3/72',
          'city': 'delhi',
          'state': 'Delhi',
          'email': 'abhishektester@gmail.com',
          'status': 'active',
        },
        'period': {'from': '2026-12-01', 'to': '2026-12-31'},
        'today': {'date': '2026-12-16', 'visits': 0, 'collection': 0},
        'retailers': {'count': 0, 'items': []},
        'distributors': {'count': 0, 'items': []},
        'visits': {'summary': [], 'items': []},
        'orders': {'count': 0, 'amount': 0, 'items': []},
        'retailer_forms': {'total': 0, 'pending': 0, 'items': []},
      },
    });

    await tester.pumpWidget(
      MaterialApp(
        home: LeaderSalesmanDetailScreen(
          salesmanId: 42,
          initialDetail: zeroDetail,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('abhishek tester'), findsOneWidget);
    expect(find.text('Samir Dewan'), findsOneWidget);
    expect(find.text('PERIOD & TODAY'), findsOneWidget);
    expect(find.text('RETAILERS'), findsOneWidget);
    expect(find.text('DISTRIBUTORS'), findsOneWidget);
    expect(find.text('VISITS'), findsOneWidget);
    expect(find.text('ORDERS'), findsOneWidget);
    expect(find.text('RETAILER FORMS'), findsOneWidget);
  });

  test('LeaderSalesmanDetail parses v1/team-leader/salesman-details API payload',
      () {
    final detail = LeaderSalesmanDetail.fromJson({
      'leader': {
        'id': 1,
        'user_id': 38,
        'name': 'Samir Dewan',
        'photo': null,
        'region': null,
      },
      'salesman_id': 29,
      'salesman_profile_id': 29,
      'salesman_user_id': 7,
      'detail': {
        'profile': {
          'id': 29,
          'team_leader_id': 1,
          'beat_route_code': 'B001-NORTH',
          'route_days': null,
          'user_id': 7,
          'salesmanid': '',
          'name': 'Sparsh Kumar',
          'address': '',
          'photo': 'salesman_7_1771596589.jpg',
          'state': 'new delhi',
          'city': 'delhi',
          'email': 'sparshkumar696@gmail.com',
          'mobile': '',
          'status': 'active',
          'date_reg': '2026-01-02 14:13:03',
        },
        'period': {'from': '2026-12-01', 'to': '2026-12-31'},
        'today': {'date': '2026-12-16', 'visits': 0, 'collection': 0},
        'retailers': {
          'count': 4,
          'items': [
            {
              'id': 167,
              'user_id': 322,
              'name': 'Avinash',
              'shop_name': 'Avinash Retailer',
              'mobile': '8368038260',
              'status': 'active',
              'category': 'D',
              'distributor_id': 4,
            },
          ],
        },
        'distributors': {
          'count': 3,
          'items': [
            {
              'id': 4,
              'user_id': 279,
              'name': 'Durga Darjee',
              'status': 'active',
            },
          ],
        },
        'visits': {'summary': [], 'items': []},
        'orders': {
          'count': 4,
          'amount': 42737,
          'items': [
            {
              'id': 979,
              'user_id': 323,
              'total': '6499.00',
              'invoice_status': 'Draft',
              'payment_status': 'Unpaid',
              'created_at': '2026-12-14 10:52:27',
            },
          ],
        },
        'retailer_forms': {
          'total': 12,
          'pending': 3,
          'items': [
            {
              'id': 80,
              'shop_name': 'Tester',
              'final_status': 'approved',
              'average_score': '3.00',
              'created_at': '2026-10-15 16:15:38',
            },
          ],
        },
      },
      'filters': {
        'salesman_id': 29,
        'salesman_profile_id': 29,
        'salesman_user_id': 7,
        'date_from': '2026-12-01',
        'date_to': '2026-12-31',
      },
      'website_source': 'team-leader-salesman-details.php',
    });

    expect(detail.leader.name, 'Samir Dewan');
    expect(detail.salesmanId, 29);
    expect(detail.salesmanUserId, 7);
    expect(detail.profile.name, 'Sparsh Kumar');
    expect(detail.profile.beatRouteCode, 'B001-NORTH');
    expect(
      detail.profile.photoUrl,
      'https://demo.orderezee.com/uploads/salesman_7_1771596589.jpg',
    );
    expect(detail.period.from, '2026-12-01');
    expect(detail.period.to, '2026-12-31');
    expect(detail.today.date, '2026-12-16');
    expect(detail.retailers.count, 4);
    expect(detail.retailers.items.first.shopName, 'Avinash Retailer');
    expect(detail.distributors.count, 3);
    expect(detail.distributors.items.first.name, 'Durga Darjee');
    expect(detail.orders.count, 4);
    expect(detail.orders.amount, 42737);
    expect(detail.orders.items.first.id, 979);
    expect(detail.retailerForms.total, 12);
    expect(detail.retailerForms.pending, 3);
    expect(detail.retailerForms.items.first.shopName, 'Tester');
    expect(detail.websiteSource, 'team-leader-salesman-details.php');
  });

  testWidgets('LeaderReportScreen renders all API sections and reloads on salesman switch',
      (tester) async {
    int? loadedId;
    String? loadedFrom;
    String? loadedTo;

    final detail29 = LeaderSalesmanDetail.fromJson({
      'leader': {'id': 1, 'user_id': 38, 'name': 'Samir Dewan'},
      'salesman_id': 29,
      'salesman_profile_id': 29,
      'salesman_user_id': 7,
      'detail': {
        'profile': {
          'id': 29,
          'team_leader_id': 1,
          'beat_route_code': 'B001-NORTH',
          'user_id': 7,
          'name': 'Sparsh Kumar',
          'state': 'new delhi',
          'city': 'delhi',
          'email': 'sparshkumar696@gmail.com',
          'status': 'active',
          'date_reg': '2026-01-02 14:13:03',
        },
        'period': {'from': '2026-12-01', 'to': '2026-12-31'},
        'today': {'date': '2026-12-16', 'visits': 0, 'collection': 0},
        'retailers': {
          'count': 1,
          'items': [
            {
              'id': 167,
              'user_id': 322,
              'name': 'Avinash',
              'shop_name': 'Avinash Retailer',
              'mobile': '8368038260',
              'status': 'active',
              'category': 'D',
              'distributor_id': 4,
            },
          ],
        },
        'distributors': {
          'count': 1,
          'items': [
            {'id': 4, 'user_id': 279, 'name': 'Durga Darjee', 'status': 'active'},
          ],
        },
        'visits': {'summary': [], 'items': []},
        'orders': {
          'count': 1,
          'amount': 6499,
          'items': [
            {
              'id': 979,
              'user_id': 323,
              'total': '6499.00',
              'invoice_status': 'Draft',
              'payment_status': 'Unpaid',
              'created_at': '2026-12-14 10:52:27',
            },
          ],
        },
        'retailer_forms': {
          'total': 1,
          'pending': 0,
          'items': [
            {
              'id': 80,
              'shop_name': 'Tester',
              'final_status': 'approved',
              'average_score': '3.00',
              'created_at': '2026-10-15 16:15:38',
            },
          ],
        },
      },
    });

    await tester.pumpWidget(
      MaterialApp(
        home: LeaderReportScreen(
          initialSalesmanId: 29,
          initialDateFrom: '2026-12-01',
          initialDateTo: '2026-12-31',
          initialSalesmen: const [
            SalesmanItem(id: 29, name: 'Sparsh Kumar', beatRoute: 'B001-NORTH'),
            SalesmanItem(id: 30, name: 'Amit Verma', beatRoute: 'B002-SOUTH'),
          ],
          detailLoader: (id, {dateFrom, dateTo}) async {
            loadedId = id;
            loadedFrom = dateFrom;
            loadedTo = dateTo;
            return detail29;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(loadedId, 29);
    expect(loadedFrom, '2026-12-01');
    expect(loadedTo, '2026-12-31');
    expect(find.text('Samir Dewan'), findsOneWidget);
    expect(find.text('2026-12-01 to 2026-12-31'), findsOneWidget);
    expect(find.text('Avinash Retailer'), findsOneWidget);
    expect(find.text('Durga Darjee'), findsOneWidget);
    expect(find.text('Order #979'), findsOneWidget);
    expect(find.text('Tester'), findsOneWidget);
  });

  test('SalesmanLeaderService.getDashboard recovers cleanly from 500 server error',
      () async {
    final dash = await SalesmanLeaderService.getDashboard(
      fetchDashboard: () async {
        throw ApiException('Server error. Please try again.', statusCode: 500);
      },
      fetchSalesmen: () async => const SalesmanPage(
        total: 2,
        active: 2,
        items: [
          SalesmanItem(
            id: 1,
            name: 'Amit Verma',
            status: 'active',
            todayVisits: 5,
            todayCollections: 3200,
          ),
          SalesmanItem(
            id: 2,
            name: 'Ravi Kumar',
            status: 'active',
            todayVisits: 3,
            todayCollections: 1800,
          ),
        ],
      ),
      fetchReviewForms: () async => const RetailerFormPage(
        total: 4,
        pendingCount: 3,
      ),
      fetchTasks: () async => const LeaderTaskPage(total: 12),
      fetchUnreadNotifications: () async => 6,
    );

    expect(dash.todayOverview.visitsCount, 8);
    expect(dash.todayOverview.collectionAmount, 5000);
    expect(dash.pendingFormsCount, 3);
    expect(dash.activeSalesmenCount, 2);
    expect(dash.totalTasksCount, 12);
    expect(dash.unreadNotifications, 6);
  });

  testWidgets(
      'SalesmanLeaderHomeTab renders without Server error banner on 500 fallback or failure',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SalesmanLeaderHomeTab(
            session: leaderSession,
            onOpenDsr: () {},
            loader: () => SalesmanLeaderService.getDashboard(
              fetchDashboard: () async {
                throw ApiException('Server error. Please try again.',
                    statusCode: 500);
              },
              fetchSalesmen: () async => const SalesmanPage(
                active: 1,
                items: [
                  SalesmanItem(
                    id: 1,
                    name: 'Amit Verma',
                    status: 'active',
                    todayVisits: 4,
                    todayCollections: 2500,
                  ),
                ],
              ),
              fetchReviewForms: () async => const RetailerFormPage(
                total: 2,
                pendingCount: 2,
              ),
              fetchTasks: () async => const LeaderTaskPage(total: 5),
              fetchUnreadNotifications: () async => 0,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Server error. Please try again.'), findsNothing);
    expect(find.text('Retry'), findsNothing);
    expect(find.text('2 Pending'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SalesmanLeaderHomeTab(
            session: leaderSession,
            onOpenDsr: () {},
            loader: () async {
              throw ApiException('Server error. Please try again.',
                  statusCode: 500);
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Server error. Please try again.'), findsNothing);
    expect(find.text('Retry'), findsNothing);
  });

  test('SalesmanPage parses v1/team-leader/manage-salesmen response', () {
    final page = SalesmanPage.fromJson({
      'salesmen': [
        {
          'id': 42,
          'user_id': 344,
          'name': 'abhishek tester',
          'address': 'C3/72',
          'state': 'Delhi',
          'city': 'delhi',
          'email': 'abhishektester@gmail.com',
          'mobile': '',
          'status': 'active',
          'has_logged_in': 0,
          'salesman_id': 42,
          'salesman_user_id': 344,
          'is_active_login': false,
          'photo_url': '',
        },
        {
          'id': 40,
          'team_leader_id': 1,
          'user_id': 274,
          'name': 'Savi Pradhan',
          'mobile': ' 9434868626',
          'status': 'active',
          'has_logged_in': 0,
        },
        {
          'id': 27,
          'user_id': 6,
          'name': 'Pooja Dhaliya Name',
          'state': 'delhi',
          'city': 'delhi',
          'mobile': '8766213456',
          'status': 'inactive',
          'photo_url': 'https://demo.orderezee.com/uploads/Pooja-Dhaliya-47798.jfif',
        },
      ],
    });

    expect(page.total, 3);
    expect(page.active, 2);
    expect(page.inactive, 1);
    expect(page.items[0].name, 'abhishek tester');
    expect(page.items[0].place, 'delhi, Delhi');
    expect(page.items[1].mobile, '9434868626');
    expect(page.items[2].isActive, isFalse);
    expect(page.items[2].photoUrl,
        'https://demo.orderezee.com/uploads/Pooja-Dhaliya-47798.jfif');
  });

  testWidgets(
      'SplashScreen opens cached session on network error and offers Go to Login when uncached',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: SplashScreen(
          key: const ValueKey('uncached'),
          checkToken: () async => true,
          fetchMe: () async {
            throw ApiException('Network error. Check your internet connection.');
          },
          loadCachedSession: () async => null,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Network error. Check your internet connection.'),
        findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Go to Login'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        home: SplashScreen(
          key: const ValueKey('cached'),
          checkToken: () async => true,
          fetchMe: () async {
            throw ApiException('Network error. Check your internet connection.');
          },
          loadCachedSession: () async => leaderSession,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(SalesmanLeaderShell), findsOneWidget);
    await tester.pump(const Duration(seconds: 31));
  });
}
