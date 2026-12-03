# Virtual Secretary 🏢

Virtual Secretary is a comprehensive gated community management system designed to streamline communication and operations between residents, security personnel, and apartment management (secretaries). Built with Flutter and Firebase, it digitizes traditional manual registers and provides a real-time ecosystem for modern living.

---

## 🚀 What is Virtual Secretary?

Virtual Secretary is a "digital concierge" for residential complexes. It replaces physical ledgers and fragmented WhatsApp groups with a unified platform. It allows residents to report maintenance issues, track incoming parcels, and be notified of visitors, while giving security and management the tools to respond efficiently.

---

## 🎯 Objectives

*   **Centralized Communication:** Provide a single source of truth for all apartment-related data and notifications.
*   **Operational Transparency:** Track the lifecycle of maintenance requests from reporting to resolution.
*   **Enhanced Security:** Digitize visitor logs and provide instant alerts to residents, ensuring only authorized entries.
*   **Logistics Management:** Simplify the handling of deliveries and parcels within the community.
*   **Paperless Environment:** Eliminate manual entry logs at security gates and management offices.

---

## 💡 The Need for Virtual Secretary

1.  **Inefficient Manual Tracking:** Traditional complexes rely on paper registers which are hard to search, easy to lose, and provide no real-time data.
2.  **Communication Gaps:** Residents often don't know when a parcel arrives or the status of their plumbing complaint.
3.  **Security Delays:** Calling every resident via intercom for visitors is time-consuming and prone to failure if the resident isn't near the handset.
4.  **Accountability:** It is difficult to hold staff or vendors accountable for delays in repairs without a digital audit trail.

---

## 🛠 State Management System

This project uses **Provider** as the primary state management solution.

*   **Why Provider?** It offers a clean separation of concerns, is easy to test, and integrates seamlessly with the Flutter widget tree.
*   **Implementation:** 
    *   `AuthService` (ChangeNotifier): Manages user sessions, roles, and profile data across the app.
    *   `CommunityService`: Handles real-time streams from Firebase Firestore for issues, visitors, and parcels.
    *   `NotificationService`: Manages device-level notifications and Firebase Cloud Messaging (FCM) topics.

---

## 📊 System Architecture & Data Flow

### Logic Diagram
```mermaid
graph TD
    A[User App] --> B{Auth Service}
    B -->|Resident| C[Resident Dashboard]
    B -->|Security| D[Security Console]
    B -->|Secretary| E[Admin Panel]

    C --> F[Report Issues/View Parcels]
    D --> G[Log Visitors/Scan Parcels]
    E --> H[Manage Community/Approve Users]

    F & G & H <--> I[(Firebase Firestore)]
    I --> J[Firebase Cloud Messaging]
    J -->|Push Notifications| A
```

### Data Flow Point-to-Point:
1.  **Request:** A Resident logs a "Plumbing Issue" via the `ResidentIssuesTab`.
2.  **Storage:** The `CommunityService` pushes this data to Firestore.
3.  **Trigger:** A Cloud Function or App Listener triggers a notification.
4.  **Action:** The Secretary sees the new "Open" issue on their dashboard and assigns a plumber.
5.  **Update:** The status changes to "In Progress", and the Resident is notified instantly.

---

## 🏗 Tech Stack

*   **Frontend:** Flutter (Dart)
*   **Backend:** Firebase (Firestore, Authentication, Storage)
*   **Notifications:** Firebase Cloud Messaging (FCM)
*   **State Management:** Provider
*   **Design System:** Material 3 with Google Fonts (Poppins)
