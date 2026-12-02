;; continuation
;; 执行态只在正常结束且有新进展时安排一次续轮。
;;
;; 语法
;; ----
;; (run start? turns final repeat?)
;;
;; 参数
;; ----
;; start? 是否实际启动本轮；turns 为过程中产生的回复；final 为轮末消息。
;; repeat? 模拟重复投递 agent_end。
;;
;; 返回值
;; ----
;; 记录的计划续轮或完成卡。等待、取消、无进展不入队。

(set! *load-path*
  (append '("../gfcode2/code" "../gfcode2/agent" "../gfcode2/ai") *load-path*)
) ;set!
(import (scheme base)
  (liii check)
  (liii go)
  (liii pi ai abort)
  (liii pi ai message)
  (liii pi code core extensions)
  (gfcode plan-mode lifecycle)
) ;import
(check-set-mode! 'report-failed)

(define (assistant text reason)
  (pi-assistant-message (list (pi-text-block text)) :stop-reason reason)
) ;define

(define (end handler msg)
  (handler 'agent_end (list (cons 'messages (list msg))))
) ;define

(define (make-execution record!)
  (let* ((extra
           (list (cons 'branch-entries (lambda () '()))
             (cons 'get-active-tools (lambda () '("read")))
             (cons 'set-active-tools! (lambda args #t))
             (cons 'append-state! (lambda args #t))
             (cons 'send-message! record!)
             (cons 'ui (lambda (key . args) (and (eq? key 'select) (caadr args))))
           ) ;list
         ) ;extra
         (handler (make-plan-session (make-extension-context :extra extra) #t))
        ) ;
    (end handler (assistant "Plan:\n1. Inspect file\n2. Report result" "stop"))
    handler
  ) ;let*
) ;define

(define (run start? turns final repeat?)
  (let* ((out '())
         (record!
           (lambda (type text display mode trigger?)
             (set! out (cons (list type display mode trigger?) out))
           ) ;lambda
         ) ;record!
         (handler (make-execution record!))
        ) ;
    (set! out '())
    (when start?
      (handler 'agent_start '())
    ) ;when
    (for-each
      (lambda (msg) (handler 'turn_end (list (cons 'message msg))))
      turns
    ) ;for-each
    (end handler final)
    (when repeat?
      (end handler final)
    ) ;when
    (reverse out)
  ) ;let*
) ;define

(define done-one (assistant "[DONE:1]" "stop"))

(define continue-once '(("plan-mode-continue" #f follow-up #t)))
(check (run #t (list done-one) done-one #t) => continue-once)
(check (run #t '() done-one #f) => continue-once)
(check (run #f '() done-one #f) => '())
(check (run #t '() (assistant "[DONE:1] [DONE:2]" "stop") #t)
  =>
  '(("plan-complete" #t next-turn #f))
) ;check
(check (run #t '() (assistant "No progress this round." "stop") #t) => '())
(check (run #t '() (assistant "[DONE:1]\n[WAIT] Please confirm the input." "stop") #f)
  =>
  '()
) ;check
(check (run #t '() (assistant "[DONE:1]" "error") #f) => '())
(check (run #t '() (assistant "[DONE:1]" "length") #f) => '())
(check (run #t (list done-one) (assistant "" "aborted") #t) => '())
;; 轮末仍显示 stop 时也要尊重已进入中止通道的 ESC。
(let ((esc (make-chan 1)))
  (pi-abort-arm-chan! esc)
  (chan-send! esc 'abort)
  (check (run #t (list done-one) done-one #f) => '())
  (pi-abort-reset!)
) ;let

;; 续轮重复旧标记时没有新进展，不能继续空转。
(let* ((sends '())
       (handler
         (make-execution (lambda (type . args) (set! sends (cons type sends))))
       ) ;handler
      ) ;
  (handler 'agent_start '())
  (end handler done-one)
  (handler 'agent_start '())
  (end handler done-one)
  (check sends => '("plan-mode-continue" "plan-mode-execute" "plan-todo-list"))
) ;let*

(check-report)
