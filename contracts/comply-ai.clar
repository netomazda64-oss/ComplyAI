;; ComplyAI - AI-Powered Compliance Checker
;; A comprehensive smart contract system for automated compliance auditing and reporting
;; Provides rule management, audit execution, and transparent compliance tracking

;; Error constants
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-RULE-NOT-FOUND (err u101))
(define-constant ERR-AUDIT-NOT-FOUND (err u102))
(define-constant ERR-INVALID-PARAMETERS (err u103))
(define-constant ERR-RULE-ALREADY-EXISTS (err u104))
(define-constant ERR-ENTITY-NOT-FOUND (err u105))
(define-constant ERR-INSUFFICIENT-PERMISSIONS (err u106))

;; Severity levels
(define-constant SEVERITY-CRITICAL u4)
(define-constant SEVERITY-HIGH u3)
(define-constant SEVERITY-MEDIUM u2)
(define-constant SEVERITY-LOW u1)

;; Compliance status constants
(define-constant STATUS-COMPLIANT u1)
(define-constant STATUS-NON-COMPLIANT u2)
(define-constant STATUS-PENDING u3)
(define-constant STATUS-PARTIAL u4)

;; Contract owner and administrators
(define-data-var contract-owner principal tx-sender)
(define-data-var audit-counter uint u0)
(define-data-var rule-counter uint u0)
(define-data-var entity-counter uint u0)

;; Administrative permissions
(define-map administrators principal bool)
(define-map auditors principal bool)

;; Compliance rules storage
(define-map compliance-rules
  uint
  {
    rule-id: uint,
    creator: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    category: (string-ascii 50),
    severity: uint,
    max-score: uint,
    min-passing-score: uint,
    active: bool,
    created-at: uint,
    updated-at: uint
  }
)

;; Entity registration for compliance tracking
(define-map registered-entities
  uint
  {
    entity-id: uint,
    owner: principal,
    name: (string-ascii 100),
    entity-type: (string-ascii 50),
    registration-date: uint,
    active: bool,
    last-audit-date: uint,
    compliance-score: uint
  }
)

;; Audit results storage
(define-map audit-results
  uint
  {
    audit-id: uint,
    entity-id: uint,
    rule-id: uint,
    auditor: principal,
    score: uint,
    max-score: uint,
    status: uint,
    findings: (string-ascii 1000),
    recommendations: (string-ascii 1000),
    audit-date: uint,
    next-audit-due: uint
  }
)

;; Entity-rule compliance tracking
(define-map entity-compliance
  {entity-id: uint, rule-id: uint}
  {
    current-status: uint,
    last-audit-id: uint,
    compliance-score: uint,
    last-updated: uint,
    audit-count: uint
  }
)

;; Compliance categories and their weights
(define-map compliance-categories
  (string-ascii 50)
  {
    category: (string-ascii 50),
    weight: uint,
    description: (string-ascii 200),
    active: bool
  }
)

;; Principal to entity mapping
(define-map principal-to-entity principal uint)

;; Initialize contract with default categories
(map-set compliance-categories "financial"
  {
    category: "financial",
    weight: u25,
    description: "Financial regulations and reporting requirements",
    active: true
  }
)

(map-set compliance-categories "security"
  {
    category: "security",
    weight: u30,
    description: "Security standards and data protection",
    active: true
  }
)

(map-set compliance-categories "operational"
  {
    category: "operational",
    weight: u25,
    description: "Operational procedures and standards",
    active: true
  }
)

(map-set compliance-categories "environmental"
  {
    category: "environmental",
    weight: u20,
    description: "Environmental regulations and sustainability",
    active: true
  }
)

;; Administrative functions
(define-public (add-administrator (admin principal))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-NOT-AUTHORIZED)
    (ok (map-set administrators admin true))
  )
)

(define-public (remove-administrator (admin principal))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-NOT-AUTHORIZED)
    (ok (map-delete administrators admin))
  )
)

(define-public (add-auditor (auditor principal))
  (begin
    (asserts! (or (is-eq tx-sender (var-get contract-owner))
                  (default-to false (map-get? administrators tx-sender))) ERR-NOT-AUTHORIZED)
    (ok (map-set auditors auditor true))
  )
)

(define-public (remove-auditor (auditor principal))
  (begin
    (asserts! (or (is-eq tx-sender (var-get contract-owner))
                  (default-to false (map-get? administrators tx-sender))) ERR-NOT-AUTHORIZED)
    (ok (map-delete auditors auditor))
  )
)

;; Rule management functions
(define-public (create-compliance-rule
    (title (string-ascii 100))
    (description (string-ascii 500))
    (category (string-ascii 50))
    (severity uint)
    (max-score uint)
    (min-passing-score uint)
  )
  (let
    (
      (rule-id (+ (var-get rule-counter) u1))
      (current-time burn-block-height)
    )
    (begin
      (asserts! (or (is-eq tx-sender (var-get contract-owner))
                    (default-to false (map-get? administrators tx-sender))) ERR-NOT-AUTHORIZED)
      (asserts! (and (> (len title) u0) (> max-score u0) (<= min-passing-score max-score)) ERR-INVALID-PARAMETERS)
      (asserts! (<= severity SEVERITY-CRITICAL) ERR-INVALID-PARAMETERS)
      (map-set compliance-rules rule-id
        {
          rule-id: rule-id,
          creator: tx-sender,
          title: title,
          description: description,
          category: category,
          severity: severity,
          max-score: max-score,
          min-passing-score: min-passing-score,
          active: true,
          created-at: current-time,
          updated-at: current-time
        }
      )
      (var-set rule-counter rule-id)
      (ok rule-id)
    )
  )
)

(define-public (update-compliance-rule
    (rule-id uint)
    (title (string-ascii 100))
    (description (string-ascii 500))
    (active bool)
  )
  (let
    (
      (existing-rule (unwrap! (map-get? compliance-rules rule-id) ERR-RULE-NOT-FOUND))
      (current-time burn-block-height)
    )
    (begin
      (asserts! (or (is-eq tx-sender (var-get contract-owner))
                    (default-to false (map-get? administrators tx-sender))
                    (is-eq tx-sender (get creator existing-rule))) ERR-NOT-AUTHORIZED)
      (map-set compliance-rules rule-id
        (merge existing-rule
          {
            title: title,
            description: description,
            active: active,
            updated-at: current-time
          }
        )
      )
      (ok true)
    )
  )
)

;; Entity registration functions
(define-public (register-entity
    (name (string-ascii 100))
    (entity-type (string-ascii 50))
  )
  (let
    (
      (entity-id (+ (var-get entity-counter) u1))
      (current-time burn-block-height)
    )
    (begin
      (asserts! (> (len name) u0) ERR-INVALID-PARAMETERS)
      (map-set registered-entities entity-id
        {
          entity-id: entity-id,
          owner: tx-sender,
          name: name,
          entity-type: entity-type,
          registration-date: current-time,
          active: true,
          last-audit-date: u0,
          compliance-score: u0
        }
      )
      (map-set principal-to-entity tx-sender entity-id)
      (var-set entity-counter entity-id)
      (ok entity-id)
    )
  )
)

;; Audit execution functions
(define-public (conduct-audit
    (entity-id uint)
    (rule-id uint)
    (score uint)
    (findings (string-ascii 1000))
    (recommendations (string-ascii 1000))
  )
  (let
    (
      (audit-id (+ (var-get audit-counter) u1))
      (current-time burn-block-height)
      (entity (unwrap! (map-get? registered-entities entity-id) ERR-ENTITY-NOT-FOUND))
      (rule (unwrap! (map-get? compliance-rules rule-id) ERR-RULE-NOT-FOUND))
      (max-score (get max-score rule))
      (min-passing-score (get min-passing-score rule))
      (status (if (>= score min-passing-score) STATUS-COMPLIANT STATUS-NON-COMPLIANT))
      (next-audit-due (+ current-time u8640000)) ;; 100 days in seconds
    )
    (begin
      (asserts! (default-to false (map-get? auditors tx-sender)) ERR-INSUFFICIENT-PERMISSIONS)
      (asserts! (<= score max-score) ERR-INVALID-PARAMETERS)
      (asserts! (get active rule) ERR-INVALID-PARAMETERS)
      (asserts! (get active entity) ERR-ENTITY-NOT-FOUND)
      
      ;; Store audit result
      (map-set audit-results audit-id
        {
          audit-id: audit-id,
          entity-id: entity-id,
          rule-id: rule-id,
          auditor: tx-sender,
          score: score,
          max-score: max-score,
          status: status,
          findings: findings,
          recommendations: recommendations,
          audit-date: current-time,
          next-audit-due: next-audit-due
        }
      )
      
      ;; Update entity compliance tracking
      (let
        (
          (existing-compliance (default-to 
            {current-status: STATUS-PENDING, last-audit-id: u0, compliance-score: u0, last-updated: u0, audit-count: u0}
            (map-get? entity-compliance {entity-id: entity-id, rule-id: rule-id})
          ))
        )
        (map-set entity-compliance {entity-id: entity-id, rule-id: rule-id}
          {
            current-status: status,
            last-audit-id: audit-id,
            compliance-score: score,
            last-updated: current-time,
            audit-count: (+ (get audit-count existing-compliance) u1)
          }
        )
      )
      
      ;; Update entity last audit date
      (map-set registered-entities entity-id
        (merge entity {last-audit-date: current-time})
      )
      
      (var-set audit-counter audit-id)
      (ok audit-id)
    )
  )
)

;; Calculate overall compliance score for an entity
(define-public (calculate-entity-compliance-score (entity-id uint))
  (let
    (
      (entity (unwrap! (map-get? registered-entities entity-id) ERR-ENTITY-NOT-FOUND))
      (current-time burn-block-height)
    )
    (begin
      (asserts! (or (is-eq tx-sender (get owner entity))
                    (default-to false (map-get? auditors tx-sender))
                    (default-to false (map-get? administrators tx-sender))) ERR-NOT-AUTHORIZED)
      ;; This is a simplified calculation - in practice would iterate through all rules
      ;; For this implementation, we'll use a basic weighted average approach
      (let ((compliance-score (calculate-weighted-score entity-id)))
        (map-set registered-entities entity-id
          (merge entity {compliance-score: compliance-score})
        )
        (ok compliance-score)
      )
    )
  )
)

;; Read-only functions for data retrieval
(define-read-only (get-compliance-rule (rule-id uint))
  (map-get? compliance-rules rule-id)
)

(define-read-only (get-entity (entity-id uint))
  (map-get? registered-entities entity-id)
)

(define-read-only (get-audit-result (audit-id uint))
  (map-get? audit-results audit-id)
)

(define-read-only (get-entity-compliance (entity-id uint) (rule-id uint))
  (map-get? entity-compliance {entity-id: entity-id, rule-id: rule-id})
)

(define-read-only (get-entity-by-principal (owner principal))
  (let ((entity-id (map-get? principal-to-entity owner)))
    (match entity-id
      id (map-get? registered-entities id)
      none
    )
  )
)

(define-read-only (is-administrator (principal principal))
  (default-to false (map-get? administrators principal))
)

(define-read-only (is-auditor (principal principal))
  (default-to false (map-get? auditors principal))
)

(define-read-only (get-contract-stats)
  {
    total-rules: (var-get rule-counter),
    total-entities: (var-get entity-counter),
    total-audits: (var-get audit-counter),
    contract-owner: (var-get contract-owner)
  }
)

(define-read-only (get-compliance-category (category (string-ascii 50)))
  (map-get? compliance-categories category)
)

;; Private helper functions
(define-private (calculate-weighted-score (entity-id uint))
  ;; Simplified calculation for demo purposes
  ;; In a real implementation, this would iterate through all compliance categories
  ;; and calculate a weighted average based on recent audit scores
  u75  ;; Return a default score for demonstration
)

(define-private (is-rule-active (rule-id uint))
  (match (map-get? compliance-rules rule-id)
    rule (get active rule)
    false
  )
)

(define-private (get-entity-owner (entity-id uint))
  (match (map-get? registered-entities entity-id)
    entity (some (get owner entity))
    none
  )
)

;; Initialize the contract owner as an administrator
(map-set administrators tx-sender true)

