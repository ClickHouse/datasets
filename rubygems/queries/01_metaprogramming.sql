-- Ruby's open classes, counted.
--
-- Ruby lets a program rewrite itself at runtime: define methods from strings, intercept calls
-- to methods that do not exist, reopen a class somebody else wrote and change it. That is the
-- language's great strength and the reason large Ruby codebases are hard to navigate, and
-- here it can be measured over a billion lines rather than asserted.
--
-- `method_missing` is the sharpest signal - a class that implements it is one whose API
-- cannot be listed by reading it. `define_method` is the tamer cousin, and `monkey patching`
-- - reopening String, Hash, Object - is the one that makes other people's code behave
-- differently.
SELECT construct,
       formatReadableQuantity(count()) AS occurrences,
       uniqExact(name) AS gems,
       round(100 * uniqExact(name) / (SELECT count() FROM rubygems_gems), 1) AS pct_of_gems
FROM
(
    SELECT name,
           multiIf(match(line, '\\bdefine_method\\b'),                   'define_method',
                   match(line, '\\bmethod_missing\\b'),                  'method_missing',
                   match(line, '\\b(instance_eval|class_eval|module_eval)\\b'), 'instance/class/module_eval',
                   match(line, '\\bsend\\s*\\(|\\bpublic_send\\b'),      'send / public_send',
                   match(line, '^\\s*class\\s+(String|Hash|Array|Object|Integer|Symbol|Numeric|Kernel)\\b'),
                       'reopening a core class',
                   match(line, '\\battr_(accessor|reader|writer)\\b'),   'attr_accessor and friends',
                   match(line, '\\bObjectSpace\\b'),                     'ObjectSpace',
                   '') AS construct
    FROM rubygems_lines
    WHERE endsWith(path, '.rb')
      AND (position(line, 'define_method') > 0 OR position(line, 'method_missing') > 0
           OR position(line, '_eval') > 0 OR position(line, 'send') > 0
           OR position(line, 'attr_') > 0 OR position(line, 'ObjectSpace') > 0
           OR match(line, '^\\s*class\\s+[A-Z]'))
)
WHERE construct != ''
GROUP BY construct
ORDER BY count() DESC;
