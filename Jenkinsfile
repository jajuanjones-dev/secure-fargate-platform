// =====================================================================
// Secure Fargate Platform: CI/CD pipeline (pipeline as code)
//
// Steps 18-19: on every push to main
//   0. IaC scan: Checkov checks the Terraform for misconfigurations    [SECURITY GATE]
//   1. Version : tag = the git commit SHA (every image traces back to exact code)
//   2. Build   : docker build (native ARM64 on the Graviton Jenkins server)
//   3. Push    : borrow the push-only role and push to ECR (skips if the tag exists,
//                because tags are immutable)
//   3b. Image gate: block if ECR's scan finds CRITICAL or HIGH CVEs   [SECURITY GATE]
//   4. Deploy  : borrow the deployer role, terraform plan, then
//      IAM gate : IAM Access Analyzer validates every IAM policy        [SECURITY GATE]
//      then terraform apply
//   5. Smoke   : wait until the live dev site reports the new version
//   6. Approve : a named human must approve before anything is promoted
//   7. Promote : tag the tested image as prod-<sha> (approved for prod).
//                Deploying it to the prod account is the next phase.
// =====================================================================
pipeline {
  agent any

  options {
    disableConcurrentBuilds()                       // one run at a time
    buildDiscarder(logRotator(numToKeepStr: '20'))  // keep the last 20 runs
    timeout(time: 90, unit: 'MINUTES')              // never hang forever (includes time waiting for approval)
  }

  // Jenkins has no open ports, so it checks GitHub for new commits every ~5 minutes
  triggers {
    pollSCM('H/5 * * * *')
  }

  environment {
    AWS_REGION   = 'us-east-1'
    ECR_REGISTRY = '905360293380.dkr.ecr.us-east-1.amazonaws.com'
    ECR_REPO     = "${ECR_REGISTRY}/sfp-app"
  }

  stages {
    stage('Security: IaC scan (Checkov)') {
      steps {
        // Any NEW misconfiguration fails the build. Accepted risks are skipped
        // inline in the .tf files with a written reason (#checkov:skip=ID:reason).
        sh '''
          docker run --rm -v "$WORKSPACE:/src" -w /src bridgecrew/checkov:latest \
            -d terraform/envs/dev --framework terraform --compact --quiet --skip-download
        '''
      }
    }

    stage('Version') {
      steps {
        script {
          env.IMAGE_TAG = sh(script: 'git rev-parse --short=12 HEAD', returnStdout: true).trim()
        }
        echo "Image tag for this run: ${env.IMAGE_TAG}"
      }
    }

    stage('Build image') {
      steps {
        dir('app') {
          sh 'docker build -t "sfp-app:${IMAGE_TAG}" .'
        }
      }
    }

    stage('Push to ECR') {
      environment {
        AWS_PROFILE = 'sfp-ci-push' // borrowed badge: can only push to the sfp-app repo
      }
      steps {
        sh '''
          set -e
          aws sts get-caller-identity --query Arn --output text

          if aws ecr describe-images --repository-name sfp-app --image-ids imageTag="${IMAGE_TAG}" >/dev/null 2>&1; then
            echo "Image ${IMAGE_TAG} already exists in ECR (tags are immutable), skipping push."
          else
            aws ecr get-login-password --region "$AWS_REGION" \
              | docker login --username AWS --password-stdin "$ECR_REGISTRY"
            docker tag "sfp-app:${IMAGE_TAG}" "${ECR_REPO}:${IMAGE_TAG}"
            docker push "${ECR_REPO}:${IMAGE_TAG}"
          fi
        '''
      }
    }

    stage('Security: image scan gate') {
      environment {
        AWS_PROFILE = 'sfp-ci-push'
      }
      steps {
        sh '''
          set -e
          echo "Waiting for ECR's vulnerability scan of ${IMAGE_TAG}..."
          DONE=no
          for i in $(seq 1 30); do
            STATUS=$(aws ecr describe-image-scan-findings --repository-name sfp-app \
              --image-id imageTag="${IMAGE_TAG}" --query 'imageScanStatus.status' --output text 2>/dev/null || echo PENDING)
            echo "Scan status: ${STATUS}"
            case "$STATUS" in
              COMPLETE|ACTIVE) DONE=yes; break ;;
              FAILED|UNSUPPORTED_IMAGE|FINDINGS_UNAVAILABLE) echo "Scan could not run: failing closed"; exit 1 ;;
            esac
            sleep 10
          done
          if [ "$DONE" != yes ]; then echo "Scan never finished: failing closed"; exit 1; fi

          # ECR leaves out the severity counts entirely when there are zero findings,
          # so an empty or null answer after a COMPLETE scan means "nothing found".
          COUNTS=$(aws ecr describe-image-scan-findings --repository-name sfp-app \
            --image-id imageTag="${IMAGE_TAG}" --query 'imageScanFindings.findingSeverityCounts' --output json || true)
          echo "Findings by severity: ${COUNTS:-none}"
          echo "${COUNTS}" | python3 -c '
import json, sys
raw = sys.stdin.read().strip()
c = json.loads(raw) if raw and raw != "null" else {}
bad = c.get("CRITICAL", 0) + c.get("HIGH", 0)
print("CRITICAL+HIGH findings:", bad)
sys.exit(1 if bad else 0)
'
        '''
      }
    }

    stage('Deploy to dev') {
      environment {
        AWS_PROFILE = 'sfp-deployer' // borrowed badge: can deploy the dev stack, can't change its own permissions
      }
      steps {
        dir('terraform/envs/dev') {
          sh '''
            set -e
            aws sts get-caller-identity --query Arn --output text
            terraform init -input=false
            terraform plan -input=false -var "app_image_tag=${IMAGE_TAG}" -out=tfplan

            echo "Security gate: IAM Access Analyzer policy validation"
            terraform show -json tfplan > plan.json
            python3 "$WORKSPACE/ci/validate_iam_policies.py" plan.json

            terraform apply -input=false tfplan
          '''
        }
      }
    }

    stage('Smoke test dev') {
      environment {
        AWS_PROFILE = 'sfp-deployer'
      }
      steps {
        dir('terraform/envs/dev') {
          sh '''
            set -e
            APP_URL=$(terraform output -raw app_url)
            echo "Checking ${APP_URL} for version ${IMAGE_TAG}"
            for i in $(seq 1 30); do
              if curl -fsS "${APP_URL}/" | grep -q "Version: ${IMAGE_TAG}"; then
                echo "Dev is serving ${IMAGE_TAG}"
                exit 0
              fi
              echo "Waiting for ECS to roll out the new version... (${i}/30)"
              sleep 20
            done
            echo "Dev never served ${IMAGE_TAG}: failing the pipeline"
            exit 1
          '''
        }
      }
    }

    stage('Approve for prod') {
      options {
        timeout(time: 60, unit: 'MINUTES') // no approval within an hour = the run stops, nothing promoted
      }
      steps {
        input message: "Dev is serving ${env.IMAGE_TAG}. Promote this exact image to prod?",
              ok: 'Approve',
              submitter: 'jjones' // only this named user can approve
      }
    }

    stage('Promote image') {
      environment {
        AWS_PROFILE = 'sfp-ci-push'
      }
      steps {
        sh '''
          set -e
          # Promotion = add a "prod-" tag to the SAME image that passed dev. No rebuild:
          # what was tested is byte-for-byte what gets promoted.
          if aws ecr describe-images --repository-name sfp-app --image-ids imageTag="prod-${IMAGE_TAG}" >/dev/null 2>&1; then
            echo "prod-${IMAGE_TAG} already exists"
          else
            MANIFEST=$(aws ecr batch-get-image --repository-name sfp-app \
              --image-ids imageTag="${IMAGE_TAG}" --query 'images[0].imageManifest' --output text)
            aws ecr put-image --repository-name sfp-app --image-tag "prod-${IMAGE_TAG}" --image-manifest "$MANIFEST" >/dev/null
          fi
          echo "Approved for prod: ${ECR_REPO}:prod-${IMAGE_TAG}"
        '''
      }
    }
  }

  post {
    always {
      sh 'docker logout "$ECR_REGISTRY" >/dev/null 2>&1 || true' // don't leave registry credentials on disk
      sh 'docker image prune -f >/dev/null 2>&1 || true'          // clean up build leftovers
    }
  }
}
