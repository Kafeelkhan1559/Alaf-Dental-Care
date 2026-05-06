enum UserRole { doctor, admin }

extension UserRoleExtension on UserRole {
  String get label {
    switch (this) {
      case UserRole.doctor:
        return 'Doctors';
      case UserRole.admin:
        return 'Clinic Admin / Receptionist';
    }
  }

  String get description {
    switch (this) {
      case UserRole.doctor:
        return 'Manage clinical records and patient care.';
      case UserRole.admin:
        return 'Manage scheduling, registration, and billing.';
    }
  }

  String get dashboardRoute {
    switch (this) {
      case UserRole.doctor:
        return '/patients';        // ← updated: doctor goes to Patients screen
      case UserRole.admin:
        return '/admin-dashboard';
    }
  }
}