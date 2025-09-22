;; Decentralized Live Event Ticketing Smart Contract
;; This contract manages the creation, sale, transfer, and verification of event tickets
;; as NFTs with tamper-proof properties and comprehensive event management capabilities

;; Error Constants
(define-constant ERR-UNAUTHORIZED-ACCESS (err u100))
(define-constant ERR-EVENT-NOT-FOUND (err u101))
(define-constant ERR-TICKET-NOT-FOUND (err u102))
(define-constant ERR-TICKET-ALREADY-USED (err u103))
(define-constant ERR-EVENT-ENDED (err u104))
(define-constant ERR-INVALID-PRICE (err u105))
(define-constant ERR-INSUFFICIENT-PAYMENT (err u106))
(define-constant ERR-SOLD-OUT (err u107))
(define-constant ERR-TRANSFER-NOT-ALLOWED (err u108))
(define-constant ERR-INVALID-TIMESTAMP (err u109))
(define-constant ERR-EVENT-ALREADY-EXISTS (err u110))
(define-constant ERR-INVALID-CAPACITY (err u111))
(define-constant ERR-REFUND-NOT-AVAILABLE (err u112))
(define-constant ERR-TICKET-NOT-OWNED (err u113))
(define-constant ERR-INVALID-INPUT (err u114))
(define-constant ERR-INVALID-RECIPIENT (err u115))

;; Validation Constants
(define-constant MIN-TICKET-PRICE u1000000) ;; 1 STX minimum
(define-constant MAX-EVENT-CAPACITY u100000) ;; Maximum 100k attendees
(define-constant MIN-EVENT-NAME-LENGTH u1)
(define-constant MAX-EVENT-NAME-LENGTH u100)
(define-constant MIN-VENUE-LENGTH u1)
(define-constant MAX-VENUE-LENGTH u200)
(define-constant REFUND-DEADLINE-HOURS u24) ;; 24 hours before event for refunds

;; Contract owner for administrative functions
(define-constant CONTRACT-OWNER tx-sender)

;; Data Variables
(define-data-var next-event-id uint u1) ;; Auto-incrementing event ID counter
(define-data-var next-ticket-id uint u1) ;; Auto-incrementing ticket ID counter
(define-data-var platform-fee-percentage uint u250) ;; 2.5% platform fee (250 basis points)

;; Event structure containing all event metadata and configuration
(define-map events uint {
    name: (string-ascii 100), ;; Event name with length constraints
    organizer: principal, ;; Event organizer's principal address
    venue: (string-ascii 200), ;; Venue name and location
    event-time: uint, ;; Event timestamp (block height or unix timestamp)
    ticket-price: uint, ;; Price per ticket in microSTX
    total-capacity: uint, ;; Maximum number of tickets available
    tickets-sold: uint, ;; Current number of tickets sold
    is-active: bool, ;; Whether event is currently active for ticket sales
    allow-transfers: bool, ;; Whether ticket transfers are permitted
    metadata-uri: (optional (string-ascii 200)) ;; Optional URI for additional metadata
})

;; Ticket structure with ownership and usage tracking
(define-map tickets uint {
    event-id: uint, ;; Reference to the associated event
    owner: principal, ;; Current ticket owner
    original-buyer: principal, ;; Original purchaser for tracking
    purchase-time: uint, ;; When ticket was purchased (block height)
    is-used: bool, ;; Whether ticket has been used for entry
    usage-time: (optional uint), ;; When ticket was used (if applicable)
    metadata: (optional (string-ascii 200)) ;; Optional ticket-specific metadata
})

;; Mapping for efficient event lookup by organizer
(define-map organizer-events principal (list 50 uint))

;; Mapping to track user's ticket ownership for quick queries
(define-map user-tickets principal (list 100 uint))

;; Revenue tracking for organizers and platform fees
(define-map organizer-revenue principal uint)
(define-data-var platform-revenue uint u0)

;; Helper function to validate venue string
(define-private (is-valid-venue (venue (string-ascii 200)))
    (and 
        (>= (len venue) MIN-VENUE-LENGTH)
        (<= (len venue) MAX-VENUE-LENGTH)
        ;; Additional validation: ensure venue is not empty
        (> (len venue) u0)
    )
)

;; Helper function to validate metadata URI
(define-private (is-valid-metadata-uri (metadata-uri (optional (string-ascii 200))))
    (match metadata-uri
        uri (and (> (len uri) u0) (<= (len uri) u200))
        true ;; None is always valid
    )
)

;; Helper function to validate recipient principal
(define-private (is-valid-principal (recipient principal))
    (not (is-eq recipient (as-contract tx-sender)))
)

;; Administrative function to update platform fee (only contract owner)
(define-public (set-platform-fee (new-fee uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (<= new-fee u1000) ERR-INVALID-PRICE) ;; Max 10% fee
        (ok (var-set platform-fee-percentage new-fee))
    )
)

;; Create a new event with comprehensive validation
(define-public (create-event 
    (name (string-ascii 100))
    (venue (string-ascii 200))
    (event-time uint)
    (ticket-price uint)
    (total-capacity uint)
    (allow-transfers bool)
    (metadata-uri (optional (string-ascii 200))))
    (let ((event-id (var-get next-event-id)))
        ;; Validate event parameters
        (asserts! (>= (len name) MIN-EVENT-NAME-LENGTH) ERR-INVALID-CAPACITY)
        (asserts! (<= (len name) MAX-EVENT-NAME-LENGTH) ERR-INVALID-CAPACITY)
        (asserts! (is-valid-venue venue) ERR-INVALID-INPUT)
        (asserts! (is-valid-metadata-uri metadata-uri) ERR-INVALID-INPUT)
        (asserts! (>= ticket-price MIN-TICKET-PRICE) ERR-INVALID-PRICE)
        (asserts! (> total-capacity u0) ERR-INVALID-CAPACITY)
        (asserts! (<= total-capacity MAX-EVENT-CAPACITY) ERR-INVALID-CAPACITY)
        (asserts! (> event-time block-height) ERR-INVALID-TIMESTAMP)
        
        ;; Store event data
        (map-set events event-id {
            name: name,
            organizer: tx-sender,
            venue: venue,
            event-time: event-time,
            ticket-price: ticket-price,
            total-capacity: total-capacity,
            tickets-sold: u0,
            is-active: true,
            allow-transfers: allow-transfers,
            metadata-uri: metadata-uri
        })
        
        ;; Update organizer's event list
        (map-set organizer-events tx-sender 
            (unwrap-panic (as-max-len? 
                (append (default-to (list) (map-get? organizer-events tx-sender)) event-id) 
                u50)))
        
        ;; Increment event ID counter
        (var-set next-event-id (+ event-id u1))
        
        (ok event-id)
    )
)

;; Purchase tickets with payment validation and ownership tracking
(define-public (buy-ticket (event-id uint) (quantity uint))
    (let (
        (event-data (unwrap! (map-get? events event-id) ERR-EVENT-NOT-FOUND))
        (total-cost (* (get ticket-price event-data) quantity))
        (platform-fee (/ (* total-cost (var-get platform-fee-percentage)) u10000))
        (organizer-payment (- total-cost platform-fee))
        (start-ticket-id (var-get next-ticket-id))
    )
        ;; Validate purchase conditions
        (asserts! (get is-active event-data) ERR-EVENT-ENDED)
        (asserts! (> quantity u0) ERR-INVALID-CAPACITY)
        (asserts! (<= (+ (get tickets-sold event-data) quantity) 
                      (get total-capacity event-data)) ERR-SOLD-OUT)
        (asserts! (> (get event-time event-data) block-height) ERR-EVENT-ENDED)
        
        ;; Process payment using stx-transfer?
        (try! (stx-transfer? total-cost tx-sender (as-contract tx-sender)))
        
        ;; Update the next ticket ID counter
        (var-set next-ticket-id (+ start-ticket-id quantity))
        
        ;; Create tickets inline using fold
        (fold create-single-ticket-inline 
              (list u0 u1 u2 u3 u4 u5 u6 u7 u8 u9 u10 u11 u12 u13 u14 u15 u16 u17 u18 u19)
              { event-id: event-id, start-id: start-ticket-id, quantity: quantity, created: u0 })
        
        ;; Update event's sold ticket count
        (map-set events event-id 
            (merge event-data { tickets-sold: (+ (get tickets-sold event-data) quantity) }))
        
        ;; Track revenue for organizer
        (map-set organizer-revenue (get organizer event-data)
            (+ (default-to u0 (map-get? organizer-revenue (get organizer event-data))) 
               organizer-payment))
        
        ;; Update platform revenue
        (var-set platform-revenue (+ (var-get platform-revenue) platform-fee))
        
        (ok quantity)
    )
)

;; Helper function for creating tickets inline
(define-private (create-single-ticket-inline 
    (index uint) 
    (context { event-id: uint, start-id: uint, quantity: uint, created: uint }))
    (if (< (get created context) (get quantity context))
        (let ((ticket-id (+ (get start-id context) (get created context))))
            ;; Create the ticket
            (map-set tickets ticket-id {
                event-id: (get event-id context),
                owner: tx-sender,
                original-buyer: tx-sender,
                purchase-time: block-height,
                is-used: false,
                usage-time: none,
                metadata: none
            })
            
            ;; Update user's ticket list
            (map-set user-tickets tx-sender
                (unwrap-panic (as-max-len?
                    (append (default-to (list) (map-get? user-tickets tx-sender)) ticket-id)
                    u100)))
            
            ;; Return updated context
            (merge context { created: (+ (get created context) u1) })
        )
        context
    )
)

;; Transfer ticket ownership with validation
(define-public (transfer-ticket (ticket-id uint) (recipient principal))
    (let ((ticket-data (unwrap! (map-get? tickets ticket-id) ERR-TICKET-NOT-FOUND))
          (event-data (unwrap! (map-get? events (get event-id ticket-data)) ERR-EVENT-NOT-FOUND)))
        ;; Validate transfer conditions
        (asserts! (is-eq (get owner ticket-data) tx-sender) ERR-TICKET-NOT-OWNED)
        (asserts! (get allow-transfers event-data) ERR-TRANSFER-NOT-ALLOWED)
        (asserts! (not (get is-used ticket-data)) ERR-TICKET-ALREADY-USED)
        (asserts! (> (get event-time event-data) block-height) ERR-EVENT-ENDED)
        (asserts! (is-valid-principal recipient) ERR-INVALID-RECIPIENT)
        (asserts! (not (is-eq recipient tx-sender)) ERR-INVALID-RECIPIENT)
        
        ;; Update ticket ownership
        (map-set tickets ticket-id 
            (merge ticket-data { owner: recipient }))
        
        ;; Update ticket lists for both parties
        (unwrap-panic (remove-ticket-from-user tx-sender ticket-id))
        (map-set user-tickets recipient
            (unwrap-panic (as-max-len?
                (append (default-to (list) (map-get? user-tickets recipient)) ticket-id)
                u100)))
        
        (ok true)
    )
)

;; Helper function to remove ticket from user's list
(define-private (remove-ticket-from-user (user principal) (ticket-id uint))
    (begin
        (let ((user-ticket-list (default-to (list) (map-get? user-tickets user))))
            (map-set user-tickets user 
                (get result (fold remove-ticket-filter user-ticket-list 
                                  { target-id: ticket-id, result: (list) })))
        )
        (ok true)
    )
)

;; Helper function for removing specific ticket ID from list using fold
(define-private (remove-ticket-filter (id uint) (acc { target-id: uint, result: (list 100 uint) }))
    (if (is-eq id (get target-id acc))
        acc  ;; Skip this ID (don't add to result)
        { 
            target-id: (get target-id acc),
            result: (unwrap-panic (as-max-len? (append (get result acc) id) u100))
        }
    )
)

;; Verify and use ticket for event entry
(define-public (use-ticket (ticket-id uint))
    (let ((ticket-data (unwrap! (map-get? tickets ticket-id) ERR-TICKET-NOT-FOUND))
          (event-data (unwrap! (map-get? events (get event-id ticket-data)) ERR-EVENT-NOT-FOUND)))
        ;; Validate ticket usage conditions
        (asserts! (is-eq (get owner ticket-data) tx-sender) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (not (get is-used ticket-data)) ERR-TICKET-ALREADY-USED)
        (asserts! (get is-active event-data) ERR-EVENT-ENDED)
        
        ;; Mark ticket as used
        (map-set tickets ticket-id 
            (merge ticket-data { 
                is-used: true, 
                usage-time: (some block-height) 
            }))
        
        (ok true)
    )
)

;; Request refund with time constraints
(define-public (refund-ticket (ticket-id uint))
    (let ((ticket-data (unwrap! (map-get? tickets ticket-id) ERR-TICKET-NOT-FOUND))
          (event-data (unwrap! (map-get? events (get event-id ticket-data)) ERR-EVENT-NOT-FOUND))
          (refund-deadline (- (get event-time event-data) REFUND-DEADLINE-HOURS)))
        ;; Validate refund conditions
        (asserts! (is-eq (get owner ticket-data) tx-sender) ERR-TICKET-NOT-OWNED)
        (asserts! (not (get is-used ticket-data)) ERR-TICKET-ALREADY-USED)
        (asserts! (> refund-deadline block-height) ERR-REFUND-NOT-AVAILABLE)
        
        ;; Calculate refund amount (minus platform fee)
        (let ((refund-amount (get ticket-price event-data))
              (platform-fee (/ (* refund-amount (var-get platform-fee-percentage)) u10000))
              (net-refund (- refund-amount platform-fee)))
            
            ;; Process refund
            (try! (as-contract (stx-transfer? net-refund tx-sender (get owner ticket-data))))
            
            ;; Remove ticket
            (map-delete tickets ticket-id)
            (unwrap-panic (remove-ticket-from-user tx-sender ticket-id))
            
            ;; Update event sold count
            (map-set events (get event-id ticket-data)
                (merge event-data { 
                    tickets-sold: (- (get tickets-sold event-data) u1) 
                }))
            
            (ok net-refund)
        )
    )
)

;; Event organizer functions
(define-public (toggle-event-active (event-id uint))
    (let ((event-data (unwrap! (map-get? events event-id) ERR-EVENT-NOT-FOUND)))
        (asserts! (is-eq (get organizer event-data) tx-sender) ERR-UNAUTHORIZED-ACCESS)
        
        (map-set events event-id 
            (merge event-data { is-active: (not (get is-active event-data)) }))
        (ok true)
    )
)

;; Withdraw organizer revenue
(define-public (withdraw-revenue)
    (let ((revenue (default-to u0 (map-get? organizer-revenue tx-sender))))
        (asserts! (> revenue u0) ERR-INSUFFICIENT-PAYMENT)
        
        (try! (as-contract (stx-transfer? revenue tx-sender tx-sender)))
        (map-delete organizer-revenue tx-sender)
        (ok revenue)
    )
)

;; Platform owner revenue withdrawal
(define-public (withdraw-platform-revenue)
    (let ((revenue (var-get platform-revenue)))
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (> revenue u0) ERR-INSUFFICIENT-PAYMENT)
        
        (try! (as-contract (stx-transfer? revenue tx-sender CONTRACT-OWNER)))
        (var-set platform-revenue u0)
        (ok revenue)
    )
)

;; Read-only functions for querying contract state
(define-read-only (get-event (event-id uint))
    (map-get? events event-id)
)

(define-read-only (get-ticket (ticket-id uint))
    (map-get? tickets ticket-id)
)

(define-read-only (get-user-tickets (user principal))
    (default-to (list) (map-get? user-tickets user))
)

(define-read-only (get-organizer-events (organizer principal))
    (default-to (list) (map-get? organizer-events organizer))
)

(define-read-only (get-organizer-revenue (organizer principal))
    (default-to u0 (map-get? organizer-revenue organizer))
)

(define-read-only (get-platform-revenue)
    (var-get platform-revenue)
)

(define-read-only (verify-ticket-ownership (ticket-id uint) (claimed-owner principal))
    (match (map-get? tickets ticket-id)
        ticket-data (is-eq (get owner ticket-data) claimed-owner)
        false
    )
)

(define-read-only (get-event-stats (event-id uint))
    (match (map-get? events event-id)
        event-data (ok {
            tickets-available: (- (get total-capacity event-data) (get tickets-sold event-data)),
            tickets-sold: (get tickets-sold event-data),
            total-capacity: (get total-capacity event-data),
            is-sold-out: (is-eq (get tickets-sold event-data) (get total-capacity event-data))
        })
        ERR-EVENT-NOT-FOUND
    )
)