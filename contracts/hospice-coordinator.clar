;; Hospice Coordinator Smart Contract
;; Coordinate care teams, manage medications, schedule visits, support families, and track patient comfort levels

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-status (err u103))
(define-constant err-not-team-member (err u104))
(define-constant err-patient-discharged (err u105))

;; Care Team Role Constants
(define-constant role-physician u1)
(define-constant role-nurse u2)
(define-constant role-social-worker u3)
(define-constant role-chaplain u4)
(define-constant role-volunteer u5)
(define-constant role-aide u6)

;; Patient Status Constants
(define-constant status-active u1)
(define-constant status-stable u2)
(define-constant status-declining u3)
(define-constant status-critical u4)
(define-constant status-discharged u5)

;; Data Variables
(define-data-var patient-id-nonce uint u0)
(define-data-var medication-id-nonce uint u0)
(define-data-var visit-id-nonce uint u0)
(define-data-var assessment-id-nonce uint u0)

;; Data Maps
(define-map care-team-members principal {role: uint, specialty: (string-ascii 100), is-active: bool})

(define-map hospice-patients
    uint
    {
        patient-name: (string-ascii 100),
        primary-caregiver: principal,
        admission-date: uint,
        primary-diagnosis: (string-ascii 200),
        care-preferences: (string-ascii 500),
        current-status: uint,
        assigned-physician: principal,
        assigned-nurse: principal,
        comfort-level: uint,
        is-active: bool
    }
)

(define-map medications
    uint
    {
        patient-id: uint,
        medication-name: (string-ascii 100),
        medication-type: (string-ascii 50),
        prescriber: principal,
        dosage: (string-ascii 100),
        frequency: (string-ascii 50),
        prescribed-date: uint,
        is-active: bool,
        purpose: (string-ascii 200)
    }
)

(define-map medication-administrations
    {medication-id: uint, admin-index: uint}
    {
        administered-by: principal,
        administration-time: uint,
        dosage-given: (string-ascii 100),
        patient-response: (string-ascii 200),
        side-effects: (string-ascii 200)
    }
)

(define-map medication-admin-count uint uint)

(define-map scheduled-visits
    uint
    {
        patient-id: uint,
        team-member: principal,
        visit-type: (string-ascii 50),
        scheduled-time: uint,
        duration: uint,
        visit-purpose: (string-ascii 300),
        is-completed: bool,
        is-emergency: bool
    }
)

(define-map visit-notes
    uint
    {
        visit-id: uint,
        interventions: (string-ascii 500),
        patient-response: (string-ascii 300),
        comfort-assessment: uint,
        follow-up-needed: bool,
        completed-by: principal,
        completion-time: uint
    }
)

(define-map comfort-assessments
    uint
    {
        patient-id: uint,
        assessed-by: principal,
        assessment-time: uint,
        pain-level: uint,
        symptoms: (string-ascii 300),
        interventions-applied: (string-ascii 400),
        effectiveness: uint,
        next-assessment-due: uint
    }
)

(define-map family-support-services
    {patient-id: uint, service-index: uint}
    {
        service-type: (string-ascii 100),
        provided-by: principal,
        service-date: uint,
        service-notes: (string-ascii 400),
        family-feedback: (string-ascii 200)
    }
)

(define-map family-service-count uint uint)

;; Authorization Functions
(define-public (add-care-team-member (member principal) (role uint) (specialty (string-ascii 100)))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (ok (map-set care-team-members member {role: role, specialty: specialty, is-active: true}))
    )
)

(define-public (deactivate-team-member (member principal))
    (let
        (
            (member-info (unwrap! (map-get? care-team-members member) err-not-found))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (ok (map-set care-team-members member (merge member-info {is-active: false})))
    )
)

(define-read-only (is-care-team-member (member principal))
    (match (map-get? care-team-members member)
        team-info (get is-active team-info)
        false
    )
)

;; Patient Management
(define-public (admit-patient
    (patient-name (string-ascii 100))
    (primary-caregiver principal)
    (primary-diagnosis (string-ascii 200))
    (care-preferences (string-ascii 500))
    (assigned-physician principal)
    (assigned-nurse principal)
)
    (let
        (
            (new-patient-id (+ (var-get patient-id-nonce) u1))
        )
        (asserts! (is-care-team-member tx-sender) err-not-team-member)
        (asserts! (is-care-team-member assigned-physician) err-not-team-member)
        (asserts! (is-care-team-member assigned-nurse) err-not-team-member)
        
        (map-set hospice-patients new-patient-id
            {
                patient-name: patient-name,
                primary-caregiver: primary-caregiver,
                admission-date: block-height,
                primary-diagnosis: primary-diagnosis,
                care-preferences: care-preferences,
                current-status: status-active,
                assigned-physician: assigned-physician,
                assigned-nurse: assigned-nurse,
                comfort-level: u5,
                is-active: true
            }
        )
        
        (map-set family-service-count new-patient-id u0)
        (var-set patient-id-nonce new-patient-id)
        (ok new-patient-id)
    )
)

(define-public (update-patient-status (patient-id uint) (new-status uint))
    (let
        (
            (patient (unwrap! (map-get? hospice-patients patient-id) err-not-found))
        )
        (asserts! (is-care-team-member tx-sender) err-not-team-member)
        (asserts! (get is-active patient) err-patient-discharged)
        
        (ok (map-set hospice-patients patient-id
            (merge patient {current-status: new-status})
        ))
    )
)

;; Medication Management
(define-public (prescribe-medication
    (patient-id uint)
    (medication-name (string-ascii 100))
    (medication-type (string-ascii 50))
    (dosage (string-ascii 100))
    (frequency (string-ascii 50))
    (purpose (string-ascii 200))
)
    (let
        (
            (patient (unwrap! (map-get? hospice-patients patient-id) err-not-found))
            (new-med-id (+ (var-get medication-id-nonce) u1))
        )
        (asserts! (is-care-team-member tx-sender) err-not-team-member)
        (asserts! (get is-active patient) err-patient-discharged)
        
        (map-set medications new-med-id
            {
                patient-id: patient-id,
                medication-name: medication-name,
                medication-type: medication-type,
                prescriber: tx-sender,
                dosage: dosage,
                frequency: frequency,
                prescribed-date: block-height,
                is-active: true,
                purpose: purpose
            }
        )
        
        (map-set medication-admin-count new-med-id u0)
        (var-set medication-id-nonce new-med-id)
        (ok new-med-id)
    )
)

(define-public (record-medication-administration
    (medication-id uint)
    (dosage-given (string-ascii 100))
    (patient-response (string-ascii 200))
    (side-effects (string-ascii 200))
)
    (let
        (
            (medication (unwrap! (map-get? medications medication-id) err-not-found))
            (patient (unwrap! (map-get? hospice-patients (get patient-id medication)) err-not-found))
            (current-count (default-to u0 (map-get? medication-admin-count medication-id)))
            (new-count (+ current-count u1))
        )
        (asserts! (is-care-team-member tx-sender) err-not-team-member)
        (asserts! (get is-active medication) err-invalid-status)
        (asserts! (get is-active patient) err-patient-discharged)
        
        (map-set medication-administrations
            {medication-id: medication-id, admin-index: new-count}
            {
                administered-by: tx-sender,
                administration-time: block-height,
                dosage-given: dosage-given,
                patient-response: patient-response,
                side-effects: side-effects
            }
        )
        
        (map-set medication-admin-count medication-id new-count)
        (ok new-count)
    )
)

;; Visit Scheduling
(define-public (schedule-visit
    (patient-id uint)
    (team-member principal)
    (visit-type (string-ascii 50))
    (scheduled-time uint)
    (duration uint)
    (visit-purpose (string-ascii 300))
    (is-emergency bool)
)
    (let
        (
            (patient (unwrap! (map-get? hospice-patients patient-id) err-not-found))
            (new-visit-id (+ (var-get visit-id-nonce) u1))
        )
        (asserts! (is-care-team-member tx-sender) err-not-team-member)
        (asserts! (is-care-team-member team-member) err-not-team-member)
        (asserts! (get is-active patient) err-patient-discharged)
        
        (map-set scheduled-visits new-visit-id
            {
                patient-id: patient-id,
                team-member: team-member,
                visit-type: visit-type,
                scheduled-time: scheduled-time,
                duration: duration,
                visit-purpose: visit-purpose,
                is-completed: false,
                is-emergency: is-emergency
            }
        )
        
        (var-set visit-id-nonce new-visit-id)
        (ok new-visit-id)
    )
)

(define-public (complete-visit
    (visit-id uint)
    (interventions (string-ascii 500))
    (patient-response (string-ascii 300))
    (comfort-assessment uint)
    (follow-up-needed bool)
)
    (let
        (
            (visit (unwrap! (map-get? scheduled-visits visit-id) err-not-found))
        )
        (asserts! (is-care-team-member tx-sender) err-not-team-member)
        (asserts! (not (get is-completed visit)) err-invalid-status)
        
        (map-set visit-notes visit-id
            {
                visit-id: visit-id,
                interventions: interventions,
                patient-response: patient-response,
                comfort-assessment: comfort-assessment,
                follow-up-needed: follow-up-needed,
                completed-by: tx-sender,
                completion-time: block-height
            }
        )
        
        (map-set scheduled-visits visit-id
            (merge visit {is-completed: true})
        )
        
        (ok true)
    )
)

;; Comfort Assessment
(define-public (record-comfort-assessment
    (patient-id uint)
    (pain-level uint)
    (symptoms (string-ascii 300))
    (interventions-applied (string-ascii 400))
    (effectiveness uint)
    (next-assessment-due uint)
)
    (let
        (
            (patient (unwrap! (map-get? hospice-patients patient-id) err-not-found))
            (new-assessment-id (+ (var-get assessment-id-nonce) u1))
        )
        (asserts! (is-care-team-member tx-sender) err-not-team-member)
        (asserts! (get is-active patient) err-patient-discharged)
        
        (map-set comfort-assessments new-assessment-id
            {
                patient-id: patient-id,
                assessed-by: tx-sender,
                assessment-time: block-height,
                pain-level: pain-level,
                symptoms: symptoms,
                interventions-applied: interventions-applied,
                effectiveness: effectiveness,
                next-assessment-due: next-assessment-due
            }
        )
        
        (map-set hospice-patients patient-id
            (merge patient {comfort-level: pain-level})
        )
        
        (var-set assessment-id-nonce new-assessment-id)
        (ok new-assessment-id)
    )
)

;; Family Support
(define-public (provide-family-support
    (patient-id uint)
    (service-type (string-ascii 100))
    (service-notes (string-ascii 400))
    (family-feedback (string-ascii 200))
)
    (let
        (
            (patient (unwrap! (map-get? hospice-patients patient-id) err-not-found))
            (current-count (default-to u0 (map-get? family-service-count patient-id)))
            (new-count (+ current-count u1))
        )
        (asserts! (is-care-team-member tx-sender) err-not-team-member)
        (asserts! (get is-active patient) err-patient-discharged)
        
        (map-set family-support-services
            {patient-id: patient-id, service-index: new-count}
            {
                service-type: service-type,
                provided-by: tx-sender,
                service-date: block-height,
                service-notes: service-notes,
                family-feedback: family-feedback
            }
        )
        
        (map-set family-service-count patient-id new-count)
        (ok new-count)
    )
)

;; Read-only Functions
(define-read-only (get-patient-info (patient-id uint))
    (ok (unwrap! (map-get? hospice-patients patient-id) err-not-found))
)

(define-read-only (get-medication-details (medication-id uint))
    (ok (unwrap! (map-get? medications medication-id) err-not-found))
)

(define-read-only (get-medication-administration (medication-id uint) (admin-index uint))
    (ok (unwrap! (map-get? medication-administrations {medication-id: medication-id, admin-index: admin-index}) err-not-found))
)

(define-read-only (get-visit-details (visit-id uint))
    (ok (unwrap! (map-get? scheduled-visits visit-id) err-not-found))
)

(define-read-only (get-visit-notes (visit-id uint))
    (ok (unwrap! (map-get? visit-notes visit-id) err-not-found))
)

(define-read-only (get-comfort-assessment (assessment-id uint))
    (ok (unwrap! (map-get? comfort-assessments assessment-id) err-not-found))
)

(define-read-only (get-family-service (patient-id uint) (service-index uint))
    (ok (unwrap! (map-get? family-support-services {patient-id: patient-id, service-index: service-index}) err-not-found))
)

(define-read-only (get-team-member-info (member principal))
    (ok (unwrap! (map-get? care-team-members member) err-not-found))
)

(define-read-only (get-admin-count (medication-id uint))
    (ok (default-to u0 (map-get? medication-admin-count medication-id)))
)

(define-read-only (get-family-service-count (patient-id uint))
    (ok (default-to u0 (map-get? family-service-count patient-id)))
)

(define-read-only (get-current-patient-nonce)
    (ok (var-get patient-id-nonce))
)

