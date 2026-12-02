(define-library (gfcode plan-mode index)
  (export extension)
  (import (scheme base)
    (liii pi code core extensions)
    (liii pi code cli args query)
    (gfcode plan-mode lifecycle)
  ) ;import
  (begin
    (define (extension api . ignored)
      (let ((flag #f) (sessions '()))
        (define (session ctx)
          (cdr (assq ctx sessions))
        ) ;define
        (define (command name description event)
          (let ((handler
                  (lambda (args command-ctx)
                   ((session (cdr (assq 'extension-context command-ctx))) event args)
                  ) ;lambda
                ) ;handler
               ) ;
            (for-each (lambda (n)
                        (register-command! api (make-extension-command-def n description handler))
                      ) ;lambda
              (list name (string-append "/" name))
            ) ;for-each
          ) ;let
        ) ;define
        (register-flag! api
          (make-extension-flag-def "--plan" "Start in read-only plan mode" :key 'plan)
        ) ;register-flag!
        (register-config-augmenter! api
          (lambda (cfg parsed) (when parsed (set! flag (pi-args-ref parsed 'plan))) cfg)
        ) ;register-config-augmenter!
        (pi-on! api
          'session_start
          (lambda (p ctx)
            (set! sessions (cons (cons ctx (make-plan-session ctx flag)) sessions))
          ) ;lambda
        ) ;pi-on!
        (for-each
          (lambda (event) (pi-on! api event (lambda (p ctx) ((session ctx) event p))))
          '(before_agent_start agent_start tool_call turn_end agent_end)
        ) ;for-each
        (command "plan" "Toggle planning mode" 'toggle)
        (command "todos" "Show plan steps" 'todos)
        "plan-mode-loaded"
      ) ;let
    ) ;define
  ) ;begin
) ;define-library
