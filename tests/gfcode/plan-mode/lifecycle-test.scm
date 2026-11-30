;; lifecycle
;; 验证规划选择菜单及其消息调度。
;;
;; 语法
;; ----
;; (exercise choice refinement)
;;
;; 参数
;; ----
;; choice 为模拟菜单选择，refinement 为编辑器结果。
;;
;; 返回值
;; ----
;; 收集到的后续消息；取消或空编辑不发送补充。

(set! *load-path*
  (append '("../gfcode2/code" "../gfcode2/agent" "../gfcode2/ai") *load-path*)
) ;set!
(import (scheme base)
  (liii check)
  (liii pi code core extensions)
  (liii pi ai message)
  (gfcode plan-mode lifecycle)
) ;import
(check-set-mode! 'report-failed)

(define (exercise choice edit)
  (let* ((active '("edit" "read" "extra"))
         (sends '())
         (menus 0)
         (notice #f)
         (extra
           (list (cons 'branch-entries (lambda () '()))
             (cons 'get-active-tools (lambda () active))
             (cons 'set-active-tools! (lambda (names) (set! active names)))
             (cons 'append-state! (lambda args #t))
             (cons 'send-message!
               (lambda args (set! sends (append sends (list (car args)))))
             ) ;cons
             (cons 'send-user-message!
               (lambda (text mode trigger) (set! sends (append sends (list text))))
             ) ;cons
             (cons 'ui
               (lambda (key . args)
                 (case key
                  ((select) (set! menus (+ menus 1)) choice)
                  ((editor) edit)
                  ((notify) (set! notice (car args)))
                  (else #f)
                 ) ;case
               ) ;lambda
             ) ;cons
           ) ;list
         ) ;extra
         (handler (make-plan-session (make-extension-context :extra extra) #t))
        ) ;
    (define (end text)
      (handler 'agent_end
        (list
          (cons 'messages (list (pi-assistant-message (list (pi-text-block text)))))
        ) ;list
      ) ;handler
    ) ;define
    (check active => '("read"))
    (end "Plan:\n1. Examine README")
    (end "No new plan")
    (check menus => 1)
    (check active => '("read"))
    (handler 'toggle '())
    (check active => '("edit" "read" "extra"))
    (handler 'todos '())
    (check notice => "No todos.")
    sends
  ) ;let*
) ;define
(check (exercise "Refine the plan" "  use blue  ")
  =>
  '("plan-todo-list" "use blue")
) ;check
(check (exercise "Refine the plan" "  ") => '())
(check (exercise "Refine the plan" #f) => '())
(check (exercise "Stay in plan mode" #f) => '())
(check (exercise #f #f) => '())

(check-report)
