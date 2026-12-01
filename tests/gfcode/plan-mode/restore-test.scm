;; restore
;; 从活动分支的快照与助手消息恢复清单。
;;
;; 语法
;; ----
;; (restore-state entries tools)
;;
;; 参数
;; ----
;; entries 是分支上有序条目，tools 是当前工具名列表。
;;
;; 返回值
;; ----
;; 最近规划状态；执行边界之前的完成标记不影响新清单。

(set! *load-path* (append '("../gfcode2/ai") *load-path*))
(import (scheme base) (liii check) (liii json) (gfcode plan-mode state))
(check-set-mode! 'report-failed)

(define tools '("bash" "read" "write"))

(define plan
  (accept-plan (toggle-plan initial-state tools) '("Inspect README" "Run tests"))
) ;define

(define exec (start-execution plan))

(define (entry state)
  (list '("type" . "custom")
    '("customType" . "plan-mode")
    (cons "data" (snapshot state))
  ) ;list
) ;define

(define boundary
  '(("type" . "custom_message") ("customType" . "plan-mode-execute"))
) ;define

(define msg
  (string->json "{\"type\":\"message\",\"message\":{\"role\":\"assistant\",\"content\":[{\"type\":\"text\",\"text\":\"[DONE:1]\"}]}}"
  ) ;string->json
) ;define
(let ((s (restore-state (list (entry exec) boundary msg (entry plan) (entry exec) boundary)
           '("read")
           #f
         ) ;restore-state
      ) ;s
     ) ;
  (check (saved-tools s) => '("read"))
  (check (map cdr (todos s)) => '(#f #f))
  (check (map cdr (todos (mark-progress s "[DONE:1] [DONE:1] [DONE:9]" #f)))
    =>
    '(#t #f)
  ) ;check
) ;let
(check
  (map cdr (todos (restore-state (list (entry exec) boundary msg) tools #f)))
  =>
  '(#t #f)
) ;check
(check (finished? (mark-progress exec "All steps are done." #t)) => #t)
(let ((s (restore-state (list (string->json "{\"type\":\"custom\",\"customType\":\"plan-mode\",\"data\":{\"enabled\":true}}"
                              ) ;string->json
                        ) ;list
           tools
           #f
         ) ;restore-state
      ) ;s
     ) ;
  (check (planning? s) => #t)
  (check (saved-tools s) => tools)
  (check (todos s) => '())
) ;let

(check-report)
