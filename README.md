# 🏥 Patient Management System (Enterprise Edition)

<div align="center">

![Microservices](https://img.shields.io/badge/Architecture-Microservices-blue?style=for-the-badge&logo=codeforces)
![Java](https://img.shields.io/badge/Java-21-orange?style=for-the-badge&logo=openjdk)
![Spring Boot](https://img.shields.io/badge/Spring_Boot-3.4.1-brightgreen?style=for-the-badge&logo=springboot)
![LocalStack](https://img.shields.io/badge/AWS-LocalStack-FF9900?style=for-the-badge&logo=amazonaws)
![Docker](https://img.shields.io/badge/Docker-Enabled-2496ED?style=for-the-badge&logo=docker)
![gRPC](https://img.shields.io/badge/gRPC-Protobuf-800080?style=for-the-badge&logo=grpc)
![Kafka](https://img.shields.io/badge/Apache-Kafka-231F20?style=for-the-badge&logo=apachekafka)

**A high-performance, event-driven healthcare ecosystem designed for modern medical facilities.**

[Architecture Deep Dive](#-architecture) • [Core Workflows](#-detailed-workflows) • [Infrastructure & DevOps](#-infrastructure--devops) • [Setup Guide](#-installation--setup) • [Design Patterns](#-design-patterns-used)

</div>

---

## 🌟 Project Overview

### The Real-World Problem
Modern healthcare providers face significant challenges in managing patient data across siloed systems. Traditional monolithic applications often struggle with:
- **Scaling bottlenecks**: An influx of new patients can crash the entire system.
- **Data Consistency**: Synchronizing billing and clinical records in real-time.
- **Performance**: High-latency REST calls between internal components.
- **Maintenance**: Updates to the billing engine require redeploying the entire hospital management portal.

### The Solution: Microservices Architecture
This project solves these issues by decomposing the domain into specialized, autonomous services. By moving from a monolith to microservices, we achieve:
1. **Independent Scalability**: Scale the `PatientService` during peak admission hours without affecting `Analytics`.
2. **Technological Flexibility**: Use the best tool for the job (e.g., gRPC for low-latency internal calls, Kafka for asynchronous data processing).
3. **Fault Isolation**: If the `BillingService` goes down, the `AuthService` and `PatientService` (for read operations) remain functional.

---

## 🏗 Architecture

### High-Level Design Decisions
- **API Gateway Pattern**: A single entry point for all clients, abstracting the internal microservice topology.
- **Polyglot Communication**:
  - **REST**: Used for external client-to-gateway and gateway-to-service communication (standardized and firewall-friendly).
  - **gRPC**: Used for high-speed, synchronous service-to-service communication (binary format, lower overhead than JSON).
  - **Apache Kafka**: Used for asynchronous, event-driven communication to ensure eventual consistency and loose coupling.
- **Decentralized Data**: Each service manages its own PostgreSQL schema via AWS RDS (simulated in LocalStack).

### System Overview Diagram
```mermaid
graph TD
    subgraph "External World"
        User([Web/Mobile Client])
    end

    User -->|HTTPS/REST| AGW[API Gateway]

    subgraph "Trust Boundary (Internal Network)"
        AGW -->|Validate Token| AS[Auth Service]
        AGW -->|JSON/REST| PS[Patient Service]
        
        PS -->|Binary/gRPC| BS[Billing Service]
        PS -->|Proto-Event| Kafka{Apache Kafka / MSK}
        
        Kafka -->|Async Consume| ANS[Analytics Service]
    end
    
    subgraph "Cloud Infrastructure (LocalStack)"
        PS --- RDS_P[(RDS Postgres - Patients)]
        AS --- RDS_A[(RDS Postgres - Users)]
        Kafka --- MSK[Amazon MSK Cluster]
        AGW --- ALB[Application Load Balancer]
    end
```

---

## 🚀 Detailed Workflows

### 🛡 1. Authentication & Security (JWT Lifecycle)
The system employs a centralized security model managed by the **API Gateway** and **Auth Service**.

1.  **Identity Challenge**: The user submits credentials via `POST /auth/login`.
2.  **Token Issuance**: `Auth Service` verifies the user against its dedicated RDS instance and generates a signed JWT containing claims (subject, expiration, etc.).
3.  **Gateway Interception**: Every request to a protected endpoint (like `/api/patients/**`) is intercepted by the Gateway's `JwtValidation` filter.
4.  **Verification Flow**: 
    - The Gateway extracts the `Authorization: Bearer <token>` header.
    - It performs a non-blocking reactive call to the `Auth Service` (`/validate`) to verify the token's integrity and expiration.
5.  **Access Granted**: If valid, the Gateway forwards the request to the target service; otherwise, it returns `401 Unauthorized`.

### 🩺 2. Patient Creation & Orchestration
This workflow demonstrates the mix of synchronous and asynchronous integration patterns.

1.  **Entry**: A clinician submits a patient registration via `POST /api/patients`.
2.  **Domain Logic**: `PatientService` validates the data (e.g., email uniqueness) and persists the record to the `patients` table.
3.  **Synchronous Provisioning (gRPC)**: 
    - The `PatientService` acts as a gRPC client.
    - It sends a `BillingRequest` to the `BillingService`.
    - `BillingService` immediately creates a billing profile and returns a `BillingResponse`.
    - This ensures that a patient cannot exist without a corresponding billing account (Atomic-like consistency across services).
4.  **Asynchronous Distribution (Kafka)**:
    - Once the primary transaction is successful, `PatientService` serializes a `PatientEvent` using Protobuf.
    - It publishes this event to the `patient` topic on the MSK cluster.

### 📊 3. Event-Driven Analytics Pipeline
The `Analytics Service` operates independently of the main request/response flow.

1.  **Subscription**: `Analytics Service` maintains a persistent connection to Kafka as part of a specific consumer group (`analytics-service-v2`).
2.  **Consumption**: When a new patient is created, the service picks up the `PatientEvent`.
3.  **Processing**: It deserializes the Protobuf payload and performs heavy computations or data warehousing operations without slowing down the `PatientService`.

---

## 🛠 Tech Stack: Why These Choices?

| Component | Technology | The "Why" |
| :--- | :--- | :--- |
| **Language** | Java 21 | Leveraging Virtual Threads (Project Loom) for high-concurrency handle. |
| **Gateway** | Spring Cloud Gateway | Provides a reactive, non-blocking routing layer with easy filter customization. |
| **S-to-S Sync** | gRPC / Protobuf | Significantly faster than REST for internal calls; provides strict contract enforcement. |
| **S-to-S Async** | Apache Kafka | Industry standard for high-throughput event streaming and decoupling. |
| **Infra** | AWS CDK (Java) | Infrastructure-as-Code (IaC) allows for reproducible environments and automated scaling. |
| **Simulation** | LocalStack | Provides a full AWS cloud environment locally without incurring costs or latency. |
| **Database** | PostgreSQL | Robust, ACID-compliant relational storage suitable for healthcare data. |

---

## 📂 Project Structure

The repository is organized into distinct modules for clear separation of concerns:

-   **`API-Gateway`**: The traffic cop. Handles routing, load balancing (via Spring Cloud LoadBalancer), and cross-cutting security concerns.
-   **`AuthService`**: The identity provider. Manages user credentials, password hashing, and JWT signing/validation logic.
-   **`PatientService`**: The core domain service. Manages the patient lifecycle and orchestrates downstream integrations.
-   **`BillingService`**: A specialized high-performance gRPC server that manages financial accounts and ledger entries.
-   **`AnalyticsService`**: A background processor that listens to the event stream to generate insights and reports.
-   **`Infrastructure`**: Contains the AWS CDK logic. It defines the VPC, MSK (Kafka), RDS (Postgres), and ECS (Fargate) clusters required to run the stack.
-   **`integration-tests`**: A dedicated suite that spins up the environment to verify cross-service communication.
-   **`api-requests` / `grpc-requests`**: Contains `.http` and `.proto` files for manual testing and documentation.

---

## 🏗 Infrastructure & DevOps

### LocalStack & AWS CDK
Instead of manual configuration, the entire infrastructure is defined as code.
-   **VPC Design**: Isolated subnets for databases (private) and services (public/private).
-   **ECS Fargate**: Containerized services run on Fargate, removing the need to manage underlying EC2 instances.
-   **Service Discovery**: Services communicate via CloudMap (e.g., `http://auth-service.patient-management.local`).
-   **Database**: RDS instances are automatically provisioned with secrets managed by AWS Secrets Manager.

### Docker Networking
In the local development environment, all services run in a shared Docker network, allowing them to resolve each other by container name, while LocalStack provides the simulated AWS backbone.

---

## 🧩 Design Patterns Used

-   **Database-per-Service**: Ensures data isolation and prevents "distributed monolith" anti-patterns.
-   **Sidecar/Filter Pattern**: Used in the API Gateway for JWT validation.
-   **Remote Procedure Call (RPC)**: Implemented via gRPC for efficient internal communication.
-   **Publisher-Subscriber**: Leveraging Kafka for decoupled event propagation.
-   **Data Transfer Object (DTO)**: Ensuring internal entities never leak to the API layer.
-   **Infrastructure-as-Code (IaC)**: Using AWS CDK for environment management.

---

## 🛡 Fault Tolerance & Scalability

### Scalability
- **Horizontal Scaling**: Every service is stateless, allowing multiple instances to be spun up behind the Load Balancer.
- **Kafka Partitioning**: The `patient` topic can be partitioned to allow multiple instances of the `Analytics Service` to process data in parallel.

### Fault Tolerance
- **Graceful Degradation**: If the `Analytics Service` fails, the `Patient Service` continues to function normally; the events will simply wait in Kafka until `Analytics` is back online.
- **Health Checks**: AWS Route53 and ALB health checks (simulated) monitor service heartbeat and automatically restart unhealthy containers.
- **Timeouts**: gRPC clients are configured with deadlines to prevent resource exhaustion during downstream service delays.

---

## 📥 Installation & Setup

### Prerequisites
* **Java 21 JDK**: Required for compiling the source code and running services.
* **Docker & Docker Compose**: Essential for containerizing the services and running LocalStack.
* **Maven 3.9+**: Used for dependency management and build automation.
* **LocalStack**: The cloud emulator. Pro version provides enhanced support for MSK and ECS.

### Running the Project

1.  **Clone & Build**
    ```bash
    git clone https://github.com/your-repo/patient-management.git
    mvn clean install -DskipTests # Build all modules and generate gRPC classes
    ```

2.  **Launch Infrastructure**
    ```bash
    localstack start -d # Start the AWS emulator in detached mode
    ```

3.  **Provision AWS Resources**
    ```bash
    cd Infrastructure
    ./localstack-deploy.sh # Runs CDK to create VPC, RDS, MSK, and ECS clusters
    ```
    *This script performs a `cloudformation deploy` which sets up the networking and database infrastructure on LocalStack.*

4.  **Start Services**
    ```bash
    docker-compose up -d # Spins up the microservice containers
    ```

---

## 📝 API Documentation

Once the services are healthy, you can explore the API contracts via Swagger UI:
- **Patient API**: `http://localhost:4004/api-docs/patients`
- **Auth API**: `http://localhost:4004/api-docs/auth`

---

<div align="center">
    <sub>Enterprise Patient Management System | 2024</sub>
</div>
