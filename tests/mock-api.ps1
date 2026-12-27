param($Router,$Workspace,$PromptFile,$TaskId,$TestHome)
Set-Variable HOME -Value $TestHome -Force -Scope Global
$env:DEEPSEEK_API_KEY='sk-fixture-not-real'
function global:Invoke-RestMethod{
 param($Method,$Uri,$Headers,$ContentType,$Body,$TimeoutSec,$MaximumRedirection)
 if($Uri -ne 'https://api.deepseek.com/chat/completions'){throw 'Wrong endpoint'}
 $r=[Text.Encoding]::UTF8.GetString($Body)|ConvertFrom-Json
 if($r.tools -or $r.model -ne 'deepseek-flash' -or $r.messages[-1].role -ne 'user'){throw 'Bad payload'}
 return [pscustomobject]@{choices=@([pscustomobject]@{finish_reason='stop';message=[pscustomobject]@{content=("Mock API reply / history count "+$r.messages.Count);reasoning_content='never display'}});usage=[pscustomobject]@{prompt_tokens=12;completion_tokens=8;total_tokens=20}}
}
if($TaskId){& $Router -Action Run -Workspace $Workspace -TaskKey api-test -TaskId $TaskId -Mode Text -PromptFile $PromptFile -SemanticChecked}
else{& $Router -Action Run -Workspace $Workspace -TaskKey api-test -Mode Text -PromptFile $PromptFile -SemanticChecked}

