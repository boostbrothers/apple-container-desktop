# Apple Container Desktop (Swift) — 실행·검증 커맨드
#
# 저장소 루트에서도 쓸 수 있다:  make -C swift open
# 새 도구 설치는 필요 없다 (make는 Command Line Tools에 포함).

APP  := .build/AppleContainerDesktop.app
BIN  := .build/debug/AppleContainerDesktop

.DEFAULT_GOAL := help
.PHONY: help build run app dmg open release check check-live smoke clean

help: ## 사용 가능한 커맨드 보기
	@echo "Apple Container Desktop (Swift)"
	@echo
	@grep -E '^[a-z-]+:.*?## .*$$' $(MAKEFILE_LIST) \
		| awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[1m%-12s\033[0m %s\n", $$1, $$2}'
	@echo

build: ## 디버그 빌드 (경고 0이 기준)
	swift build

run: ## 개발용 실행 — 터미널에 붙어서 뜬다. Ctrl-C로 종료
	swift run AppleContainerDesktop

release: ## 릴리스 빌드
	swift build -c release

app: ## .app 번들 생성 (릴리스 빌드 + Info.plist + 아이콘 + ad-hoc 서명)
	./scripts/make-app.sh

dmg: ## 배포용 DMG 생성 (Apple.Container.Desktop_<VERSION>_aarch64.dmg)
	./scripts/make-dmg.sh

open: app ## 번들을 만들어 실제 앱처럼 실행 (권장)
	open $(APP)

check: ## 순수 로직 체크 (프로세스·파일 IO 없음)
	swift run ContainerKitChecks

check-live: ## 실제 container CLI 호출 + 내 projects.json 디코딩까지 검증
	swift run ContainerKitChecks --live --real-store

# 사람이 눈으로 봐야 하는 화면·정책까지 한 번에 훑는다.
# --force-onboarding 은 설정 파일이 있어도 온보딩 화면을 띄우고,
# --smoke-close-window 는 3초 뒤 창을 닫아 트레이 상주 정책을 확인한다.
smoke: build ## 온보딩 화면·창 닫기 정책 스모크 (각 5초)
	@echo "== 온보딩 화면 (5초) =="
	@$(BIN) --force-onboarding & sleep 5; pkill -f "$(BIN)" || true
	@echo "== 창 닫기 후 생존 (7초) =="
	@$(BIN) --smoke-close-window & sleep 7; \
		if pgrep -f "$(BIN)" > /dev/null; then \
			echo "OK: 창을 닫아도 앱이 살아있다"; pkill -f "$(BIN)"; \
		else echo "FAIL: 창을 닫자 앱이 종료됐다"; exit 1; fi

clean: ## 빌드 산출물 삭제 (.app 번들·DMG 포함 — .build 안에 있다)
	swift package clean
	rm -rf $(APP) .build/*.dmg
