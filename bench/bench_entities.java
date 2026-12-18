import java.util.ArrayList;

class bench_entities {
    // Not final: the other four versions read a variable, and javac folds a final constant into the code.
    static int WIDTH = 1000;
    static int HEIGHT = 600;

    static int depth(int n) {
        if (n == 0) {
            return 0;
        }
        return 1 + depth(n - 1);
    }

    static class Entity {
        int x, y, vx, vy;

        Entity(int x, int y, int vx, int vy) {
            this.x = x;
            this.y = y;
            this.vx = vx;
            this.vy = vy;
        }

        int move() {
            x = (x + vx) % WIDTH;
            y = (y + vy) % HEIGHT;
            return x + y;
        }
    }

    static class Spinner extends Entity {
        int turns = 0;

        Spinner(int x, int y, int vx, int vy) {
            super(x, y, vx, vy);
        }

        @Override
        int move() {
            turns += 1;
            return super.move() + depth(turns % 8);
        }
    }

    static ArrayList<Entity> make(int count) {
        ArrayList<Entity> entities = new ArrayList<>();
        for (int i = 1; i <= count; i++) {
            if (i % 4 == 0) {
                entities.add(new Spinner(i % WIDTH, i % HEIGHT, i % 7 + 1, i % 5 + 1));
            } else {
                entities.add(new Entity(i % WIDTH, i % HEIGHT, i % 7 + 1, i % 5 + 1));
            }
        }
        return entities;
    }

    static long run(ArrayList<Entity> entities, int frames) {
        long acc = 0;
        for (int frame = 1; frame <= frames; frame++) {
            for (Entity e : entities) {
                acc += e.move();
            }
        }
        return acc;
    }

    public static void main(String[] args) {
        int count = 2000, frames = 500;
        for (int w = 0; w < 3; w++) run(make(count), frames / 10); // warm-up, discarded
        ArrayList<Entity> entities = make(count);
        long t0 = cpu();
        long acc = run(entities, frames);
        long t1 = cpu();
        System.out.printf("java   entities %d = %d  time: %.4fs%n", count * frames, acc, (t1 - t0) / 1e9);
    }

    static long cpu() {
        return java.lang.management.ManagementFactory.getThreadMXBean().getCurrentThreadCpuTime();
    }
}
