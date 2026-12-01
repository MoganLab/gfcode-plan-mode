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
;; Execute 工作期间显示 Working，完成、中止或 Stay 后恢复空闲。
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
  (liii tui)
  (liii path)
  (liii uuid)
  (liii pi ai message)
  (liii pi agent queue)
  (liii pi code core extensions)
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
      (cond
       ((= calls 1)
        (pi-assistant-message (list (pi-text-block "Plan:\n1. Inspect file"))
          :stop-reason "stop"
        ) ;pi-assistant-message
       ) ;
       (else (pi-app-poll-events! app)
         (check (visible? "1. ☐ Inspect file") => #t)
         (check (visible? "Working") => #t)
         (pi-assistant-message
           (list (pi-text-block (if (equal? stop-reason "stop") "[DONE:1]" "")))
           :stop-reason stop-reason
         ) ;pi-assistant-message
       ) ;else
      ) ;cond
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
        (check calls => (if (= choice 0) 2 1))
        (check (visible? "Working") => #f)
        (when (equal? stop-reason "aborted")
          (check (visible? "Aborted") => #t)
          (check (visible? "1. ☐ Inspect file") => #t)
        ) ;when
      ) ;lambda
      (lambda () (when (file-exists? file) (delete-file file)))
    ) ;dynamic-wind
  ) ;let*
) ;define
(check-plan-ui 0 "stop")
(check-plan-ui 0 "aborted")
(check-plan-ui 1 "stop")

(check-report)
