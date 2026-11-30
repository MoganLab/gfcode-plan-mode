;; rules
;; 检查规划态命令及计划文本解析。
;;
;; 语法
;; ----
;; (safe-command? command) / (plan-lines text)
;;
;; 参数
;; ----
;; command 为命令字符串，text 为助手输出。
;;
;; 返回值
;; ----
;; 命令是否允许，或最后有效计划的步骤列表；无计划返回空列表。

(import (scheme base) (liii check) (gfcode plan-mode rules))
(check-set-mode! 'report-failed)
(check (map safe-command?
         '("git status" "git diff --stat" "ls | pwd" "git log && git add ."
           "git branch -D main" "ls > out" "cat 'file name'" "cat \"$(date)\""
           "git diff --output=x")
       ) ;map
  =>
  '(#t #t #t #f #f #f #t #f #f)
) ;check
(check (plan-lines "Plan:\n1. Old draft\n**Plan:**\n1. Inspect the file\n2) Run the tests\nPlan:"
       ) ;plan-lines
  =>
  '("Inspect the file" "Run the tests")
) ;check
(check (plan-lines #f) => '())
(check (step-done? "[DONE:1] [DONE:11]" 1) => #t)
(check (step-done? "[DONE:11]" 1) => #f)
(check (plan-complete? "The plan is not complete") => #f)

(check-report)
