;; 在不执行 shell 的前提下判定工具；解析器只取最后有效计划。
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
