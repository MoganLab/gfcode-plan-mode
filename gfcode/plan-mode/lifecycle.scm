(define-library (gfcode plan-mode lifecycle)
  (export make-plan-session)
  (import (scheme base)
    (liii list)
    (liii string)
    (liii json)
    (liii pi code core extensions)
    (gfcode plan-mode rules)
    (gfcode plan-mode state)
  ) ;import
  (begin
    (define (make-plan-session ctx flag)
      (define (call key . args)
        (apply (cdr (assq key (extension-context-extra ctx))) args)
      ) ;define
      (define (ui key . args)
        (apply call 'ui key args)
      ) ;define
      (define (tools)
        (call 'get-active-tools)
      ) ;define
      (define entries (call 'branch-entries))
      (define state (restore-state entries (tools) flag))
      (define (render!)
        (ui 'status
          "plan-mode"
          (cond ((planning? state) "⏸ plan")
                ((executing? state)
                 (format #f "📋 ~D/~D" (count cdr (todos state)) (length (todos state)))
                ) ;
                (else #f)
          ) ;cond
        ) ;ui
        (ui 'widget "plan-mode" (and (executing? state) (todo-lines state)))
      ) ;define
      (define (commit! next)
        (set! state next)
        (call 'append-state! "plan-mode" (snapshot state))
        (render!)
      ) ;define
      (define (toggle!)
        (let ((next (toggle-plan state (tools))))
          (call 'set-active-tools!
            (if (planning? next) (planning-tools (saved-tools next)) (saved-tools state))
          ) ;call
          (commit! next)
          #t
        ) ;let
      ) ;define
      (define (prompt base)
        (cond
         ((planning? state)
          (string-append base
            "\nPlan mode: investigate only; never modify files. "
            (if (member "questionnaire" (tools))
              (string-append "Use questionnaire to clarify requirements. "
                "When the user submits an answer, use it to refine the plan now; "
                "do not merely acknowledge it or wait for a separate request to continue. "
              ) ;string-append
              "Ask for clarification in text if needed. "
            ) ;if
            "Finish with Plan: on its own line and numbered steps."
          ) ;string-append
         ) ;
         ((executing? state)
          (string-append base
            "\nExecute the plan; report [DONE:n] when step n is complete.\n"
            (if (member "questionnaire" (tools))
              (string-append "When the user submits a questionnaire answer, use it to "
                "resume the current unfinished step without repeating completed work "
                "or waiting for a separate request to continue.\n"
              ) ;string-append
              ""
            ) ;if
            (string-join (todo-lines state) "\n")
          ) ;string-append
         ) ;
         (else base)
        ) ;cond
      ) ;define
      (define (card!)
        (call 'send-message!
          "plan-todo-list"
          (string-join (todo-lines state) "\n")
          #t
          'follow-up
          #f
        ) ;call
      ) ;define
      (define (choose! lines)
        (commit! (accept-plan state lines))
        (let* ((execute "Execute the plan (track progress)")
               (refine "Refine the plan")
               (choice (ui 'select "Plan mode - what next?" (list execute "Stay in plan mode" refine))
               ) ;choice
              ) ;
          (cond ((equal? choice execute)
                 (call 'set-active-tools! (saved-tools state))
                 (commit! (start-execution state))
                 (card!)
                 (call 'send-message!
                   "plan-mode-execute"
                   "Execute the listed steps. Report [DONE:n] after completing each step."
                   #t
                   'follow-up
                   #t
                 ) ;call
                ) ;
                ((equal? choice refine)
                 (let ((text (ui 'editor "Refine the plan:" "")))
                   (when
                     (and (string? text) (not (string-null? (string-trim-both text))))
                     (card!)
                     (call 'send-user-message! (string-trim-both text) 'follow-up #t)
                   ) ;when
                 ) ;let
                ) ;
          ) ;cond
        ) ;let*
      ) ;define
      (define (progress! text final?)
        (let ((next (mark-progress state text final?)))
          (cond
           ((and final? (finished? next))
            (call 'send-message!
              "plan-complete"
              (string-append "Plan complete!\n" (string-join (todo-lines next) "\n"))
              #t
              'next-turn
              #f
            ) ;call
            (commit! initial-state)
           ) ;
           ((not (equal? (todos state) (todos next))) (commit! next))
          ) ;cond
        ) ;let
      ) ;define
      (when (planning? state)
        (call 'set-active-tools! (planning-tools (saved-tools state)))
      ) ;when
      (when
        (and flag
          (planning? state)
          (not
            (any (lambda (e) (equal? (json-ref e "customType") "plan-mode")) entries)
          ) ;not
        ) ;and
        (call 'append-state! "plan-mode" (snapshot state))
      ) ;when
      (when (or flag (planning? state) (executing? state))
        (render!)
      ) ;when
      (lambda (event payload)
        (case event
         ((toggle) (toggle!))
         ((todos)
          (ui 'notify
            (if (null? (todos state)) "No todos." (string-join (todo-lines state) "\n"))
          ) ;ui
          #t
         ) ;
         ((before_agent_start)
          (list
            (cons 'system-prompt (prompt (cdr (assq 'system-prompt payload))))
          ) ;list
         ) ;
         ((tool_call)
          (and (planning? state)
            (equal? "bash" (cdr (assq 'name payload)))
            (not
              (let ((input (cdr (or (assq 'input payload) '(input)))))
                (and (json-object? input) (safe-command? (json-ref input "command")))
              ) ;let
            ) ;not
            '(block "Plan mode: command is not read-only")
          ) ;and
         ) ;
         ((turn_end)
          (when (executing? state)
            (progress! (assistant-text (cdr (assq 'message payload))) #f)
          ) ;when
         ) ;
         ((agent_end)
          (let* ((msgs (cdr (assq 'messages payload)))
                 (text
                   (if (pair? msgs) (assistant-text (car (reverse msgs))) "")
                 ) ;text
                ) ;
            (cond
             ((planning? state)
              (let ((lines (plan-lines text)))
                (when (pair? lines)
                  (choose! lines)
                ) ;when
              ) ;let
             ) ;
             ((executing? state) (progress! text #t))
            ) ;cond
          ) ;let*
         ) ;
        ) ;case
      ) ;lambda
    ) ;define
  ) ;begin
) ;define-library
