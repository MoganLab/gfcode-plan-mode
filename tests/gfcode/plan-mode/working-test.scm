;; working
;; 在虚拟终端检查 Plan 菜单后的 Working 边框与待办清单。
;;
;; 语法
;; ----
;; (check-plan-ui choice stop-reason)
;;
;; 参数
;; ----
;; choice 为菜单选项下标；stop-reason 为执行请求的停止原因。
;;
;; 返回值
;; ----
;; Execute 逐步续跑且只完成一次；完成、中止或 Stay 后恢复空闲。
(set! *load-path*
  (append '("../gfcode2/app" "../gfcode2/code" "../gfcode2/agent"
            "../gfcode2/ai" "../gfcode2/gfsh" "../gfcode2/bash"
            "../gfcode2/highlight")
    *load-path*
  ) ;append
) ;set!
(import (scheme base)
  (liii check)
  (liii list)
  (liii string)
  (liii json)
  (liii tui)
  (liii path)
  (liii uuid)
  (liii pi ai message)
  (liii pi agent queue)
  (liii pi code core extensions)
  (liii pi code core compaction session)
  (liii pi app interactive app)
  (liii pi app interactive extension-ui)
  (liii pi app interactive worker)
) ;import
(check-set-mode! 'report-failed)

(define (check-plan-ui choice stop-reason)
  (let* ((reg (make-extension-registry))
         (calls 0)
         (app (make-pi-app :terminal (make-virtual-terminal :width 90 :height 32)))
         (events (pi-app-event-chan app))
         (file (path->string (path-join (path-temp-dir) (uuid4))))
        ) ;
    (define (visible? text)
      (any (lambda (line) (string-contains? line text))
        (alt-screen-lines (pi-app-screen app))
      ) ;any
    ) ;define
    (define (request p c msgs sp tools emit timeout)
      (set! calls (+ calls 1))
      (when (> calls 4)
        (error "Unexpected model request")
      ) ;when
      (cond
       ((= calls 1)
        (pi-assistant-message (list (pi-text-block "Plan:\n1. Inspect file\n2. Check result\n3. Report findings")
                              ) ;list
          :stop-reason "stop"
        ) ;pi-assistant-message
       ) ;
       (else (pi-app-poll-events! app)
         (let* ((step (- calls 1))
                (todo (list-ref '("1. ☐ Inspect file"
                                  "2. ☐ Check result"
                                  "3. ☐ Report findings")
                        (- step 1)
                      ) ;list-ref
                ) ;todo
                (text (if (equal? stop-reason "stop") (format #f "[DONE:~D]" step) ""))
               ) ;
           (check (visible? todo) => #t)
           (check (visible? "Working") => #t)
           (check (string-contains? sp todo) => #t)
           (pi-assistant-message (list (pi-text-block text)) :stop-reason stop-reason)
         ) ;let*
       ) ;else
      ) ;cond
    ) ;define
    (define (cards)
      (map (lambda (e) (json-ref e "customType"))
        (filter (lambda (e) (equal? "custom_message" (json-ref e "type")))
          (pi-read-session-entries file)
        ) ;filter
      ) ;map
    ) ;define
    (dynamic-wind (lambda () #t)
      (lambda ()
        (check (cdr (assq 'status (pi-load-extension "gfcode/plan-mode/index.scm" reg)))
          =>
          'ok
        ) ;check
        (for-each
          (lambda (fn) (fn '() '((plan . #t))))
          (extension-registry-augmenters-list reg)
        ) ;for-each
        (pi-queue-set-busy! (pi-app-queue app))
        (pi-tui-run-worker '((no-skills . #t) (no-auto-compact . #t))
          (list '(provider . "deepseek")
            '(api-key . "test")
            '(tools "read")
            (cons 'registry reg)
            (cons 'config-dir (path-temp-dir))
            (cons 'request-fn request)
            (cons 'extension-ui
              (cons (cons 'select (lambda (title options) (list-ref options choice)))
                (make-extension-ui events #f)
              ) ;cons
            ) ;cons
          ) ;list
          "plan"
          events
          file
        ) ;pi-tui-run-worker
        (pi-app-poll-events! app)
        (check (visible? "Working") => #f)
        (cond ((= choice 1) (check calls => 1) (check (cards) => '()))
              ((equal? stop-reason "aborted")
               (check calls => 2)
               (check (cards) => '("plan-todo-list" "plan-mode-execute"))
               (check (visible? "Aborted") => #t)
               (check (visible? "1. ☐ Inspect file") => #t)
              ) ;
              (else (check calls => 4)
                (check (cards)
                  =>
                  '("plan-todo-list" "plan-mode-execute" "plan-mode-continue"
                    "plan-mode-continue" "plan-complete")
                ) ;check
              ) ;else
        ) ;cond
      ) ;lambda
      (lambda () (when (file-exists? file) (delete-file file)))
    ) ;dynamic-wind
  ) ;let*
) ;define
(check-plan-ui 0 "stop")
(check-plan-ui 0 "aborted")
(check-plan-ui 1 "stop")

(check-report)
