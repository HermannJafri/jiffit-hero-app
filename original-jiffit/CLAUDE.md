## Where to push

`main` is the branch of record. DigitalOcean still deploys some components
from `feature/project-brain-remediation`, so push every change to both until
the owner says the components have been repointed:

```
git push origin main
git push origin main:feature/project-brain-remediation
```

Both are deliberately kept at the same commit; where they differ, `main` is
the correct one. Changing a component's branch in DigitalOcean does not by
itself deploy the tip — it has served months-old cached refs — so follow any
branch change with Actions → Force Rebuild and Deploy, then verify from
outside rather than assuming.
